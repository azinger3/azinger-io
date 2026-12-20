require "test_helper"
require "tmpdir"

class LocalPreviewTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    host! "localhost"
    @user = User.create!(email: "testparentuser@example.invalid", display_name: "testparentuser", admin: true)
    @channel = Channel.create!(video_platform_channel_id: "demo-test", title: "Test channel")
    @subscription = UserChannel.create!(user: @user, channel: @channel)
    Video.create!(channel: @channel, title: "A sample episode", is_short: false)
    Video.create!(channel: @channel, title: "A sample short", is_short: true)
    register_family(@user)
    post channels_pin_setup_path, params: { parent_pin: "1234", parent_pin_confirmation: "1234" }
    assert_redirected_to channels_settings_path
  end

  test "watcher shows subscribed videos and filters by channel" do
    get channels_watch_path
    assert_response :success
    assert_select "h1", /Good to see you/
    assert_select ".video-card", count: 2
    assert_select '[data-controller="player"][data-player-base-url-value="https://player.example/embed"]'
    assert_select 'dialog.player-dialog[aria-label="Now watching"] .player-header > button[aria-label="Close player"]'
    assert_select '.player-header > *', count: 2
    assert_select '.player-header .eyebrow', text: "NOW WATCHING"
    get channels_watch_path(channel: @channel.id)
    assert_response :success
    assert_select ".video-card", count: 2
  end

  test "video cards show publish age in hours, days, months, and years" do
    video = Video.find_by!(title: "A sample episode")

    {
      4.hours.ago => /hours ago/,
      5.days.ago => /days ago/,
      2.months.ago => /months ago/,
      2.years.ago => /years ago/
    }.each do |published_at, age|
      video.update!(published_at: published_at)
      get channels_watch_path
      assert_select ".video-age[datetime=?]", published_at.iso8601, text: age
    end
  end

  test "Shorts use unletterboxed YouTube thumbnails while other images retain their URLs" do
    short = Video.find_by!(title: "A sample short")
    episode = Video.find_by!(title: "A sample episode")
    short.update!(thumbnail_url: "https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg")
    episode.update!(thumbnail_url: "https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg")

    get channels_watch_path
    assert_select ".short-card img[src=?]", "https://i.ytimg.com/vi/abcdefghijk/mqdefault.jpg"
    assert_select ".episode-card img[src=?]", episode.thumbnail_url

    short.update!(thumbnail_url: "https://i.ytimg.com/vi/abcdefghijk/default.jpg")
    get channels_watch_path
    assert_select ".short-card img[src=?]", "https://i.ytimg.com/vi/abcdefghijk/mqdefault.jpg"

    short.update!(thumbnail_url: "https://i.ytimg.com/custom/thumbnail.jpg")
    get channels_watch_path
    assert_select ".short-card img[src=?]", short.thumbnail_url

    short.update!(thumbnail_url: "https://example.invalid/thumbnail.jpg")
    get channels_watch_path
    assert_select ".short-card img", count: 0
    assert_select ".short-card .thumbnail-art", count: 1
  end

  test "watcher reports a missing player URL without hiding the library" do
    previous_url = ENV.delete("VIDEO_PLATFORM_PLAYER_BASE_URL")
    previous_path = Rails.configuration.x.appconfig_path
    Dir.mktmpdir do |root|
      Rails.configuration.x.appconfig_path = File.join(root, "appconfig.env")
      get channels_watch_path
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
    get channels_watch_path
    assert_select ".video-card", count: 0
    patch channels_settings_path, params: { channel_ids: [ @channel.id ] }
    assert @subscription.reload.active?
  end

  test "settings and request fields retain their labels and placeholders" do
    get channels_settings_path
    assert_select '.floating-field label[for="family_profile_name"]', text: "Watcher name"
    assert_select '.floating-field input#family_profile_name[placeholder="Watcher name"]'
    assert_select '.floating-field label[for="q"]', text: "Search channels"
    assert_select '.floating-field input#handle[aria-describedby="channel-handle-hint"]'

    get channels_admin_path
    assert_select '.floating-field[data-field="forHandle"] label[for="video_platform_forHandle"]', text: "Handle"
    assert_select '.floating-field[data-field="forHandle"] input#video_platform_forHandle[placeholder="Handle"]'
  end

  test "cached suggestion endpoint reactivates a channel without an import" do
    channel = Channel.create!(video_platform_channel_id: "case-test", title: "Test suggestion", handle: "@benazelart")
    subscription = UserChannel.create!(user: @user, channel: channel, active: false)
    post channels_add_suggestion_path(channel)
    assert_redirected_to channels_settings_path
    assert subscription.reload.active?
    assert_empty ChannelImport.all
  end

  test "settings panels follow the preferred order with and without recent imports" do
    expected = [
      "Add a video platform channel", "Your channels", "Find channels", "Who’s watching?"
    ]
    get channels_settings_path
    assert_select "main > section.settings-card h2" do |headings|
      assert_equal expected + [ "A little extra peace of mind", "Family account" ], headings.map(&:text)
    end

    import = @user.channel_imports.create!(kind: "handle", target: "@example")
    get channels_settings_path
    assert_select "main > section.settings-card h2" do |headings|
      assert_equal expected + [ "Recent channel imports", "A little extra peace of mind", "Family account" ], headings.map(&:text)
    end
    assert_select "main > section.settings-card" do |cards|
      assert_equal %w[channel-add channels search users history lock account], cards.map { |card|
        card.css(".card-heading .card-icon svg[aria-hidden='true'] use").map { |icon| icon["href"].split("#").last }.sole
      }
    end
    assert_select 'a[href=?]', channels_import_status_path(import), text: "View import"
    icon_path = css_select('use[href$="#channel-add"]').sole["href"].split("#").first
    assert_match %r{\A/channels/assets/panel-icons-[^/]+\.svg\z}, icon_path
    get icon_path
    assert_response :success
    assert_equal "image/svg+xml", response.media_type
    assert_equal %w[channel-add search users history account], Nokogiri::XML(response.body).xpath("//*[local-name()='symbol']/@id").map(&:value)
  end

  test "settings and tools use the unblocked paths for navigation and forms" do
    get channels_watch_path
    assert_select 'a[href="/channels/preferences"]'
    get "/channels/preferences"
    assert_response :success
    assert_select 'form[action="/channels/preferences"]'
    assert_select 'form[action="/channels/preferences/channels"]'
    assert_select 'form[action="/channels/preferences/search"]'
    assert_select 'a[href="/channels/tools"]'
    get "/channels/tools"
    assert_response :success
    assert_select 'form[action="/channels/tools/request"]'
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
    assert_select "h2", /Request collection/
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

    log = ApiRequestLog.create!(triggered_by_user: @user, endpoint: "channels.list", query_params: { "part" => "snippet", "id" => "channel-id" })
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

  test "admin tools reject a watcher profile" do
    profile = @user.family_profiles.create!(name: "Watcher")
    post channels_select_profile_path(profile)
    get channels_admin_path
    assert_response :not_found
    post channels_video_platform_request_path
    assert_response :not_found
  end

  test "adding an invalid channel displays an error without importing" do
    previous = ENV["VIDEO_PLATFORM_API_KEY"]
    ENV["VIDEO_PLATFORM_API_KEY"] = "fake-key"
    perform_enqueued_jobs { post channels_add_channel_path, params: { handle: "https://example.com" } }
    assert_redirected_to channels_import_status_path(ChannelImport.last)
    follow_redirect!
    assert_select "[role=alert]", /Enter a video platform handle/
  ensure
    ENV["VIDEO_PLATFORM_API_KEY"] = previous
  end

  test "channel imports run in the background and duplicate submissions share progress" do
    assert_enqueued_jobs 1, only: ChannelImportJob do
      post channels_add_channel_path, params: { handle: "@example" }
    end
    import = ChannelImport.last
    assert_redirected_to channels_import_status_path(import)
    assert_equal "queued", import.status
    assert_no_enqueued_jobs only: ChannelImportJob do
      post channels_add_channel_path, params: { handle: "@example" }
    end
    assert_redirected_to channels_import_status_path(import)
    get channels_import_status_path(import)
    assert_select 'head > noscript > meta[http-equiv="refresh"][content="3"]'
    assert_select 'head > meta[http-equiv="refresh"]', count: 0
    assert_select '[role="status"]', /Importing/
    assert_select '[data-controller="channel-import"][data-channel-import-url-value=?]', channels_import_status_path(import)
    assert_select ".import-progress.is-active"
    assert_no_match(/Animation is illustrative/, response.body)
    get channels_import_status_path(import), headers: { "Accept" => "application/json" }
    assert_response :success
    assert_equal "application/json", response.media_type
    assert_equal({ "status" => "queued", "result_message" => nil }, response.parsed_body)
    sync = Object.new
    sync.define_singleton_method(:by_handle) { |_| Channel.create!(video_platform_channel_id: "job-test", title: "Test channel") }
    sync.define_singleton_method(:skipped_video_count) { 2 }
    original_new = VideoPlatformChannelSync.method(:new)
    VideoPlatformChannelSync.singleton_class.define_method(:new) { |**| sync }
    perform_enqueued_jobs
    assert_equal "succeeded", import.reload.status
    get channels_import_status_path(import)
    assert_select '[role="status"]', text: "Synced Test channel. Skipped 2 videos from other channels."
    assert_select ".import-progress.is-succeeded"
    assert_select '[data-controller="channel-import"]', count: 0
    assert_select 'meta[http-equiv="refresh"]', count: 0
    get channels_import_status_path(import), headers: { "Accept" => "application/json" }
    assert_equal({ "status" => "succeeded", "result_message" => "Synced Test channel. Skipped 2 videos from other channels." }, response.parsed_body)
    assert_equal "no-store", response.headers["Cache-Control"]
    get channels_settings_path
    assert_select "a[href=?]", channels_import_status_path(import)
  ensure
    VideoPlatformChannelSync.singleton_class.define_method(:new, original_new) if original_new
  end

  test "channel import status is private to the family" do
    other = User.create!(email: "other@example.invalid", display_name: "Other", admin: true)
    import = ChannelImport.create!(user: other, kind: "handle", target: "@other")
    get channels_import_status_path(import)
    assert_response :not_found
    get channels_import_status_path(import), headers: { "Accept" => "application/json" }
    assert_response :not_found
  end

  test "failed channel imports report the error without showing success" do
    import = @user.channel_imports.create!(kind: "handle", target: "@example", status: "failed", result_message: "Import failed.")
    get channels_import_status_path(import)
    assert_select '[role="alert"]', text: "Import failed."
    assert_select ".import-progress.is-succeeded", count: 0
    get channels_import_status_path(import), headers: { "Accept" => "application/json" }
    assert_equal({ "status" => "failed", "result_message" => "Import failed." }, response.parsed_body)
  end

  test "an enqueue failure is visible and permits another attempt" do
    job = Object.new
    job.define_singleton_method(:job_id) { "failed-job" }
    job.define_singleton_method(:enqueue) { raise SolidQueue::Job::EnqueueError, "Queue unavailable" }
    original_new = ChannelImportJob.method(:new)
    ChannelImportJob.singleton_class.define_method(:new) { |*| job }
    post channels_add_channel_path, params: { handle: "@example" }
    assert_redirected_to channels_settings_path
    follow_redirect!
    assert_select '[role="alert"]', /Could not start the import/
    assert_equal "failed", ChannelImport.last.status
    assert_not ChannelImport.where(status: %w[queued running]).exists?
  ensure
    ChannelImportJob.singleton_class.define_method(:new, original_new) if original_new
  end

  test "pwa manifest stays under channels" do
    get channels_manifest_path
    assert_response :success
    assert_equal "/channels/login", response.parsed_body.fetch("start_url")
    assert_equal "/channels", response.parsed_body.fetch("scope")
    response.parsed_body.fetch("icons").each do |icon|
      path = Rails.root.join("public", icon.fetch("src").delete_prefix("/"))
      header = path.binread(24)
      assert_equal "\x89PNG\r\n\x1A\n".b, header.byteslice(0, 8)
      width, height = header.byteslice(16, 8).unpack("NN")
      assert_equal "#{width}x#{height}", icon.fetch("sizes")
    end
    get "/channels/manifest.json"
    assert_response :success
    assert_equal "/channels/login", response.parsed_body.fetch("start_url")
    get channels_service_worker_path
    assert_response :success
    assert_equal "/channels", response.headers["Service-Worker-Allowed"]
  end
end
