require "test_helper"

class LocalPreviewTest < ActionDispatch::IntegrationTest
  setup do
    host! "localhost"
    @user = User.create!(email: "preview@example.invalid", display_name: "Preview household", admin: true)
    @channel = Channel.create!(youtube_channel_id: "demo-test", title: "Test channel")
    @subscription = UserChannel.create!(user: @user, channel: @channel)
    Video.create!(channel: @channel, title: "A sample episode", is_short: false)
    Video.create!(channel: @channel, title: "A sample short", is_short: true)
  end

  test "watcher shows subscribed videos and filters by channel" do
    get channels_path
    assert_response :success
    assert_select "h1", /Good to see you/
    assert_select ".video-card", count: 2
    get channels_path(channel: @channel.id)
    assert_response :success
    assert_select ".video-card", count: 2
  end

  test "settings persist the whitelist including an empty selection" do
    patch channels_settings_path, params: { channel_ids: [] }
    assert_redirected_to channels_settings_path
    assert_not @subscription.reload.active?
    get channels_path
    assert_select ".video-card", count: 0
    patch channels_settings_path, params: { channel_ids: [ @channel.id ] }
    assert @subscription.reload.active?
  end

  test "local preview rejects non-loopback clients and non-local hosts" do
    get channels_admin_path, headers: { "REMOTE_ADDR" => "192.0.2.1" }
    assert_response :not_found
    host! "example.com"
    get channels_path
    assert_response :not_found
  end

  test "admin preview is explicit about missing authentication" do
    get channels_admin_path
    assert_response :success
    assert_select "p", /Passkeys, invitations, recovery/
  end

  test "pwa manifest stays under channels" do
    get channels_manifest_path
    assert_response :success
    assert_equal "/channels", response.parsed_body.fetch("start_url")
    assert_equal "/channels", response.parsed_body.fetch("scope")
    response.parsed_body.fetch("icons").each do |icon|
      path = Rails.root.join("public", icon.fetch("src").delete_prefix("/"))
      header = path.binread(24)
      assert_equal "\x89PNG\r\n\x1A\n".b, header.byteslice(0, 8)
      width, height = header.byteslice(16, 8).unpack("NN")
      assert_equal "#{width}x#{height}", icon.fetch("sizes")
    end
    get channels_service_worker_path
    assert_response :success
    assert_equal "/channels", response.headers["Service-Worker-Allowed"]
  end
end
