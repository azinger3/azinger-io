require "test_helper"

class PasskeyAccessTest < ActionDispatch::IntegrationTest
  setup do
    host! "localhost"
    @parent = User.create!(email: "parent@example.invalid", display_name: "testparentuser", admin: true)
    @kid = User.create!(email: "kid@example.invalid", display_name: "testkiduser", whitelist_owner: @parent)
    channel = Channel.create!(video_platform_channel_id: "auth-test", title: "Shared channel")
    UserChannel.create!(user: @parent, channel: channel)
    Video.create!(channel: channel, title: "Shared video")
  end

  test "parent signs in and can invite a watcher who sees but cannot change the whitelist" do
    get channels_path
    assert_redirected_to channels_login_path
    parent_client = register_passkey(@parent)
    get channels_admin_path
    assert_response :success
    post channels_invitations_path(user_id: @kid.id)
    assert_response :success
    token = response.body.match(%r{/channels/register#([A-Za-z0-9_-]+)})[1]
    delete channels_logout_path
    assert_redirected_to channels_login_path
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    assert_response :success
    kid_client = WebAuthn::FakeClient.new("http://localhost")
    kid_credential = kid_client.create(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_registration_path, params: { credential: kid_credential }, as: :json
    assert_response :success
    get channels_path
    assert_response :success
    assert_select ".video-card", text: /Shared video/
    assert_select "a", text: /Manage channels/, count: 0
    get channels_settings_path
    assert_response :not_found
    patch channels_settings_path, params: { channel_ids: [] }
    assert_response :not_found
    post channels_add_channel_path, params: { handle: "@braves" }
    assert_response :not_found
    get channels_admin_path
    assert_response :not_found
    post channels_invitations_path(user_id: @kid.id)
    assert_response :not_found
    delete channels_logout_path
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    assert_response :unprocessable_entity

    post channels_login_options_path, params: { user_id: @parent.id }, as: :json
    assertion = parent_client.get(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :success
    get channels_admin_path
    assert_response :success
  end

  test "expired revoked and already used invitations cannot start registration" do
    token = InviteCode.issue!(user: @kid, created_by: @parent)
    invite = InviteCode.last
    invite.update!(expires_at: 1.second.ago)
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    assert_response :unprocessable_entity
    invite.update!(expires_at: 1.hour.from_now, revoked_at: Time.current)
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    assert_response :unprocessable_entity
    invite.update!(revoked_at: nil, used_by: @kid)
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    assert_response :unprocessable_entity
  end

  test "registration rejects unverified users, wrong origins and consumed challenges" do
    token = InviteCode.issue!(user: @kid, created_by: @parent)
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    challenge = response.parsed_body.fetch("challenge")
    client = WebAuthn::FakeClient.new("http://localhost")
    credential = client.create(challenge: challenge, user_verified: false)
    post channels_registration_path, params: { credential: credential }, as: :json
    assert_response :unprocessable_entity
    post channels_registration_path, params: { credential: credential }, as: :json
    assert_response :unprocessable_entity
    assert_empty @kid.credentials

    post channels_registration_options_path, params: { invite_token: token }, as: :json
    wrong_origin = WebAuthn::FakeClient.new("http://localhost:9999")
    credential = wrong_origin.create(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_registration_path, params: { credential: credential }, as: :json
    assert_response :unprocessable_entity
    assert_empty @kid.credentials
  end

  test "login rejects wrong challenge, unverified user and replay" do
    client = register_passkey(@parent)
    delete channels_logout_path
    post channels_login_options_path, params: { user_id: @parent.id }, as: :json
    challenge = response.parsed_body.fetch("challenge")
    assertion = client.get(challenge: challenge, user_verified: false)
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :unprocessable_entity
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :unprocessable_entity

    post channels_login_options_path, params: { user_id: @parent.id }, as: :json
    assertion = client.get(challenge: challenge, user_verified: true)
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :unprocessable_entity
    get channels_admin_path
    assert_redirected_to channels_login_path
  end

  test "login challenges are bound to the selected account and expire" do
    parent_client = register_passkey(@parent)
    delete channels_logout_path
    register_passkey(@kid)
    delete channels_logout_path
    post channels_login_options_path, params: { user_id: @kid.id }, as: :json
    assertion = parent_client.get(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :unprocessable_entity

    post channels_login_options_path, params: { user_id: @parent.id }, as: :json
    assertion = parent_client.get(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    PasskeyChallenge.last.update!(expires_at: 1.second.ago)
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :unprocessable_entity
  end

  test "revoked invitations cannot finish a pending registration" do
    token = InviteCode.issue!(user: @kid, created_by: @parent)
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    client = WebAuthn::FakeClient.new("http://localhost")
    credential = client.create(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    InviteCode.last.update!(revoked_at: Time.current)
    post channels_registration_path, params: { credential: credential }, as: :json
    assert_response :unprocessable_entity
    assert_empty @kid.credentials
  end

  test "logout revokes the persisted session" do
    register_passkey(@parent)
    old_token_digest = LoginSession.last.token_digest
    delete channels_logout_path
    assert_not LoginSession.exists?(token_digest: old_token_digest)
    get channels_path
    assert_redirected_to channels_login_path
  end

  test "passkey endpoints reject remote addresses and non-localhost hosts" do
    get channels_login_path, headers: { "REMOTE_ADDR" => "192.0.2.1" }
    assert_response :not_found
    host! "127.0.0.1"
    get channels_login_path
    assert_response :not_found
  end
end
