require "test_helper"

class AccessTest < ActionDispatch::IntegrationTest
  setup do
    host! "localhost"
    @parent = User.create!(email: "parent@example.invalid", username: "testparentuser", display_name: "testparentuser", admin: true)
    @other = User.create!(email: "other@example.invalid", username: "anotherparent", display_name: "anotherparent", admin: true)
    @profile = @parent.family_profiles.create!(name: "testkiduser")
    channel = Channel.create!(video_platform_channel_id: "auth-test", title: "Shared channel")
    UserChannel.create!(user: @parent, channel: channel)
    Video.create!(channel: channel, title: "Shared video")
  end

  test "a watcher sees but cannot change the whitelist and a parent can sign back in" do
    get channels_watch_path
    assert_redirected_to channels_login_path
    register_family(@parent)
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
    post channels_login_path, params: { username: @parent.username }
    assert_redirected_to channels_profiles_path
    post channels_unlock_parent_path, params: { parent_pin: "1234" }
    get channels_admin_path
    assert_response :success
  end

  test "simultaneous invitations cannot receive the same active code" do
    original = SecureRandom.method(:random_number)
    choices = [ 7, 7, 8 ]
    SecureRandom.singleton_class.define_method(:random_number) { |_| choices.shift }
    InviteCode.issue_with_code!(user: @parent, created_by: nil)
    _, code = InviteCode.issue_with_code!(user: @other, created_by: nil)
    assert_equal "0008", code
  ensure
    SecureRandom.singleton_class.define_method(:random_number, original)
  end

  test "invitation code attempts are limited across sessions while a link remains usable" do
    token, code = InviteCode.issue_with_code!(user: @other, created_by: @parent)
    5.times do
      post channels_register_path, params: { username: @other.username, invite_code: "wrong" }
      assert_response :unprocessable_entity
    end
    open_session do |other|
      other.host! "localhost"
      other.post channels_register_path, params: { username: @other.username, invite_code: code }
      assert_equal 429, other.response.status
    end
    post channels_register_path, params: { username: @other.username, invite_token: token }
    assert_redirected_to channels_profiles_path
  end

  test "logout revokes the persisted session" do
    register_family(@parent)
    old_token_digest = LoginSession.last.token_digest
    delete channels_logout_path
    assert_not LoginSession.exists?(token_digest: old_token_digest)
    get channels_watch_path
    assert_redirected_to channels_login_path
  end

  test "local access rejects remote addresses and non-local hosts" do
    get channels_login_path, headers: { "REMOTE_ADDR" => "192.0.2.1" }
    assert_response :not_found
    host! "127.0.0.1"
    get channels_login_path
    assert_response :success
    host! "example.com"
    get channels_login_path
    assert_response :not_found
  end
end
