require "test_helper"

class PasskeyAccessTest < ActionDispatch::IntegrationTest
  setup do
    host! "localhost"
    @parent = User.create!(email: "parent@example.invalid", username: "testparentuser", display_name: "testparentuser", admin: true)
    @kid = User.create!(email: "kid@example.invalid", username: "anotherparent", display_name: "anotherparent", admin: true)
    @profile = @parent.family_profiles.create!(name: "testkiduser")
    channel = Channel.create!(video_platform_channel_id: "auth-test", title: "Shared channel")
    UserChannel.create!(user: @parent, channel: channel)
    Video.create!(channel: channel, title: "Shared video")
  end

  test "parent signs in and a watcher sees but cannot change the whitelist" do
    get channels_watch_path
    assert_redirected_to channels_login_path
    parent_client = register_passkey(@parent)
    post channels_pin_setup_path, params: { parent_pin: "1234", parent_pin_confirmation: "1234" }
    assert_redirected_to channels_settings_path
    post channels_select_profile_path(@profile)
    get channels_watch_path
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
    delete channels_logout_path
    post channels_login_options_path, params: { username: @parent.username }, as: :json
    assertion = parent_client.get(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :success
    post channels_unlock_parent_path, params: { parent_pin: "1234" }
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

  test "a short code registers once and also consumes its invitation link" do
    token, code = InviteCode.issue_with_code!(user: @kid, created_by: @parent)
    invite = InviteCode.last
    assert_not_equal code, invite.registration_code_digest
    post channels_registration_options_path, params: { invite_code: code }, as: :json
    assert_response :success
    client = WebAuthn::FakeClient.new("http://localhost")
    credential = client.create(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_registration_path, params: { credential: credential }, as: :json
    assert_response :success
    assert_equal @kid.id, invite.reload.used_by_id
    post channels_registration_options_path, params: { invite_code: code }, as: :json
    assert_response :unprocessable_entity
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    assert_response :unprocessable_entity
  end

  test "expired or revoked short codes fail while an unexpired link remains usable" do
    token, code = InviteCode.issue_with_code!(user: @kid, created_by: @parent)
    invite = InviteCode.last
    invite.update!(registration_code_expires_at: 1.second.ago)
    post channels_registration_options_path, params: { invite_code: code }, as: :json
    assert_response :unprocessable_entity
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    assert_response :success
    invite.update!(registration_code_expires_at: 1.hour.from_now, revoked_at: Time.current)
    post channels_registration_options_path, params: { invite_code: code }, as: :json
    assert_response :unprocessable_entity
  end

  test "code attempts are limited across sessions but invitation links still work" do
    token, code = InviteCode.issue_with_code!(user: @kid, created_by: @parent)
    5.times do
      post channels_registration_options_path, params: { invite_code: "wrong" }, as: :json
      assert_response :unprocessable_entity
    end
    open_session do |other|
      other.host! "localhost"
      other.post channels_registration_options_path, params: { invite_code: code }, as: :json
      assert_equal 429, other.response.status
    end
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    assert_response :success

    travel 16.minutes do
      _, next_code = InviteCode.issue_with_code!(user: @kid, created_by: @parent)
      post channels_registration_options_path, params: { invite_code: next_code }, as: :json
      assert_response :success
    end
  end

  test "short-code registration cannot finish after the code expires" do
    _, code = InviteCode.issue_with_code!(user: @kid, created_by: @parent)
    InviteCode.last.update!(registration_code_expires_at: 1.minute.from_now)
    post channels_registration_options_path, params: { invite_code: code }, as: :json
    client = WebAuthn::FakeClient.new("http://localhost")
    credential = client.create(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    travel 2.minutes do
      post channels_registration_path, params: { credential: credential }, as: :json
      assert_response :unprocessable_entity
    end
    assert_empty @kid.credentials
  end

  test "simultaneous invitations cannot receive the same active code" do
    original = SecureRandom.method(:random_number)
    choices = [ 7, 7, 8 ]
    SecureRandom.singleton_class.define_method(:random_number) { |_| choices.shift }
    InviteCode.issue_with_code!(user: @parent, created_by: nil)
    _, code = InviteCode.issue_with_code!(user: @kid, created_by: @parent)
    assert_equal "0008", code
  ensure
    SecureRandom.singleton_class.define_method(:random_number, original)
  end

  test "sign in requests the selected account's registered credential" do
    register_passkey(@parent)
    delete channels_logout_path
    post channels_login_options_path, params: { username: @parent.username }, as: :json
    assert_response :success
    assert_equal [ @parent.credentials.first.external_id ], response.parsed_body.fetch("allowCredentials").map { |credential| credential.fetch("id") }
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
    post channels_login_options_path, params: { username: @parent.username }, as: :json
    challenge = response.parsed_body.fetch("challenge")
    assertion = client.get(challenge: challenge, user_verified: false)
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :unprocessable_entity
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :unprocessable_entity

    post channels_login_options_path, params: { username: @parent.username }, as: :json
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
    post channels_login_options_path, params: { username: @kid.username }, as: :json
    assertion = parent_client.get(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :unprocessable_entity

    post channels_login_options_path, params: { username: @parent.username }, as: :json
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
    get channels_watch_path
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
