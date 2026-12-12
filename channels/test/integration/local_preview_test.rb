require "test_helper"
require "tmpdir"

class LocalPreviewTest < ActionDispatch::IntegrationTest
  setup do
    host! "localhost"
    @user = User.create!(email: "testparentuser@example.invalid", display_name: "testparentuser", admin: true)
    @channel = Channel.create!(video_platform_channel_id: "demo-test", title: "Test channel")
    @subscription = UserChannel.create!(user: @user, channel: @channel)
    Video.create!(channel: @channel, title: "A sample episode", is_short: false)
    Video.create!(channel: @channel, title: "A sample short", is_short: true)
    register_passkey(@user)
  end

  test "watcher shows subscribed videos and filters by channel" do
    get channels_path
    assert_response :success
    assert_select "h1", /Good to see you/
    assert_select ".video-card", count: 2
    assert_select '[data-controller="player"][data-player-base-url-value="https://player.example/embed"]'
    assert_select 'dialog.player-dialog[aria-labelledby="player-title"] .player-header > button:first-child[aria-label="Close player"]'
    get channels_path(channel: @channel.id)
    assert_response :success
    assert_select ".video-card", count: 2
  end

  test "watcher reports a missing player URL without hiding the library" do
    previous_url = ENV.delete("VIDEO_PLATFORM_PLAYER_BASE_URL")
    previous_path = Rails.configuration.x.appconfig_path
    Dir.mktmpdir do |root|
      Rails.configuration.x.appconfig_path = File.join(root, "appconfig.env")
      get channels_path
      assert_response :success
      assert_select '[role="alert"]', /VIDEO_PLATFORM_PLAYER_BASE_URL is missing/
      assert_select '[data-controller="player"]:not([data-player-base-url-value])'
      assert_select ".video-card", count: 2
    end
  ensure
    ENV["VIDEO_PLATFORM_PLAYER_BASE_URL"] = previous_url
    Rails.configuration.x.appconfig_path = previous_path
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

  test "admin preview shows access management" do
    get channels_admin_path
    assert_response :success
    assert_select "h2", /Household & access/
    assert_select 'form[data-video-platform-form-base-url-value="https://video-platform.example/api/v3"]'
  end

  test "admin collection offers ready-to-send Braves requests and preserves replayed filters" do
    get channels_admin_path
    assert_select 'nav[aria-label="Request collection"] a', count: 4
    assert_select 'input[name="endpoint"][value="channels.list"]'
    assert_select 'input[name="video_platform[part]"][value="snippet,contentDetails"]'
    assert_select 'input[name="video_platform[forHandle]"][value="@braves"]'
    assert_select 'input[name="video_platform[id]"]' do |inputs|
      assert_equal "", inputs.first["value"].to_s
    end

    get channels_admin_path(preset: "playlistItems.list")
    assert_select 'input[name="video_platform[playlistId]"][value="UUNWnkblY5_kmf4OQ9l0LgnA"]'
    get channels_admin_path(preset: "videos.list")
    assert_select 'input[name="video_platform[id]"][value="snUTxD2peQk"]'
    get channels_admin_path(preset: "search.list")
    assert_select 'input[name="video_platform[channelId]"][value="UCNWnkblY5_kmf4OQ9l0LgnA"]'
    assert_select 'input[name="video_platform[q]"][value="Braves"]'

    log = ApiRequestLog.create!(endpoint: "channels.list", query_params: { "part" => "snippet", "id" => "channel-id" })
    get channels_admin_path(replay: log.id)
    assert_select 'input[name="video_platform[forHandle]"]' do |inputs|
      assert_equal "", inputs.first["value"].to_s
    end
    assert_select 'input[name="video_platform[id]"][value="channel-id"]'
  end

  test "each preset sends its own parameters and keeps them visible with the response" do
    requests = []
    transport = ->(uri, _) {
      requests << [ uri.path, URI.decode_www_form(uri.query).to_h ]
      { status: 200, body: %({"items":[{"title":"Braves — ¡Vamos!"}]}).b }
    }
    client = VideoPlatformApiClient.new(user: @user, api_key: "fake-key", transport: transport)

    VideoPlatformApiClient.singleton_class.define_method(:new) { |**| client }
    stubbed = true
    WatcherController::REQUEST_PRESETS.each do |endpoint, preset|
      post channels_video_platform_request_path, params: { endpoint: endpoint, video_platform: preset[:params] }
      assert_response :see_other
      assert_equal preset[:params], requests.last.last
      assert_equal "/api/v3/#{endpoint.split('.').first}", requests.last.first
      follow_redirect!
      assert_select 'input[name="endpoint"][value=?]', endpoint
      preset[:params].each do |key, value|
        assert_select "input[name=?][value=?]", "video_platform[#{key}]", value
      end
      assert_select ".request-response", /Response #/
      assert_select ".request-response pre", /Braves — ¡Vamos!/
    end
  ensure
    VideoPlatformApiClient.singleton_class.remove_method(:new) if stubbed
  end

  test "admin shows a configuration error and disables requests when the base URL is missing" do
    previous_url = ENV.delete("VIDEO_PLATFORM_API_BASE_URL")
    previous_path = Rails.configuration.x.appconfig_path
    Dir.mktmpdir do |root|
      Rails.configuration.x.appconfig_path = File.join(root, "appconfig.env")
      get channels_admin_path
      assert_response :success
      assert_select "[role=alert]", /VIDEO_PLATFORM_API_BASE_URL is missing/
      assert_select 'input[type=submit][value="Send request"][disabled]'
    end
  ensure
    ENV["VIDEO_PLATFORM_API_BASE_URL"] = previous_url
    Rails.configuration.x.appconfig_path = previous_path
  end

  test "a configuration error keeps the selected request" do
    previous_path = Rails.configuration.x.keyvault_path
    previous_keys = ENV.to_h.slice("VIDEO_PLATFORM_API_KEY", "YOUTUBE_API_KEY")
    ENV.delete("VIDEO_PLATFORM_API_KEY")
    ENV.delete("YOUTUBE_API_KEY")
    Dir.mktmpdir do |root|
      Rails.configuration.x.keyvault_path = File.join(root, "missing.env")
      post channels_video_platform_request_path, params: { endpoint: "videos.list" }
      follow_redirect!
      assert_select "[role=alert]", /VIDEO_PLATFORM_API_KEY is missing/
      assert_select 'input[name="endpoint"][value="videos.list"]'
      assert_select 'input[name="video_platform[id]"][value="snUTxD2peQk"]'
    end
  ensure
    Rails.configuration.x.keyvault_path = previous_path
    %w[VIDEO_PLATFORM_API_KEY YOUTUBE_API_KEY].each { |key| ENV[key] = previous_keys[key] }
  end

  test "admin tools reject non-admin preview users" do
    @user.update!(admin: false)
    get channels_admin_path
    assert_response :not_found
    post channels_video_platform_request_path
    assert_response :not_found
  end

  test "adding an invalid channel displays an error without importing" do
    previous = ENV["VIDEO_PLATFORM_API_KEY"]
    ENV["VIDEO_PLATFORM_API_KEY"] = "fake-key"
    post channels_add_channel_path, params: { handle: "https://example.com" }
    assert_redirected_to channels_settings_path
    follow_redirect!
    assert_select "[role=alert]", /Enter a video platform handle/
  ensure
    ENV["VIDEO_PLATFORM_API_KEY"] = previous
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
