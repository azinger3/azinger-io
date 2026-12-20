require "test_helper"
require "tmpdir"

class VideoPlatformIntegrationTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(email: "video-platform-test@example.invalid", display_name: "Test", admin: true)
  end

  test "reads the key from the configured keyvault without setting the process environment" do
    Dir.mktmpdir do |root|
      path = File.join(root, "keyvault.env")
      File.write(path, "VIDEO_PLATFORM_API_KEY='fake-private-key'\n")
      previous_path = Rails.configuration.x.keyvault_path
      previous_keys = ENV.to_h.slice("VIDEO_PLATFORM_API_KEY", "YOUTUBE_API_KEY")
      Rails.configuration.x.keyvault_path = path
      ENV.delete("VIDEO_PLATFORM_API_KEY")
      ENV.delete("YOUTUBE_API_KEY")
      assert_equal "fake-private-key", VideoPlatformApiClient.configured_key
      assert_nil ENV["VIDEO_PLATFORM_API_KEY"]
      ENV["VIDEO_PLATFORM_API_KEY"] = "environment-key"
      assert_equal "environment-key", VideoPlatformApiClient.configured_key
      ENV.delete("VIDEO_PLATFORM_API_KEY")
      File.write(path, "YOUTUBE_API_KEY='legacy-key'\n")
      assert_equal "legacy-key", VideoPlatformApiClient.configured_key
      File.write(path, "VIDEO_PLATFORM_API_KEY=$OTHER_VARIABLE\n")
      assert_raises(VideoPlatformApiClient::Error) { VideoPlatformApiClient.configured_key }
    ensure
      Rails.configuration.x.keyvault_path = previous_path
      %w[VIDEO_PLATFORM_API_KEY YOUTUBE_API_KEY].each { |key| ENV[key] = previous_keys[key] }
    end
  end

  test "reads and validates the API base URL from the private app configuration" do
    Dir.mktmpdir do |root|
      path = File.join(root, "appconfig.env")
      previous_path = Rails.configuration.x.appconfig_path
      previous_url = ENV["VIDEO_PLATFORM_API_BASE_URL"]
      Rails.configuration.x.appconfig_path = path
      ENV.delete("VIDEO_PLATFORM_API_BASE_URL")

      File.write(path, "VIDEO_PLATFORM_API_BASE_URL='https://configured.example/custom/v3/'\n")
      assert_equal "https://configured.example/custom/v3", VideoPlatformApiClient.configured_base_url
      ENV["VIDEO_PLATFORM_API_BASE_URL"] = "https://override.example/api"
      assert_equal "https://override.example/api", VideoPlatformApiClient.configured_base_url
      ENV.delete("VIDEO_PLATFORM_API_BASE_URL")
      [ "http://insecure.example", "https://user:pass@example.com/api", "https://example.com/api?key=secret", "$OTHER_VARIABLE" ].each do |url|
        File.write(path, "VIDEO_PLATFORM_API_BASE_URL='#{url}'\n")
        assert_raises(VideoPlatformApiClient::Error) { VideoPlatformApiClient.configured_base_url }
      end
      File.write(path, "")
      assert_raises(VideoPlatformApiClient::Error) { VideoPlatformApiClient.configured_base_url }
    ensure
      Rails.configuration.x.appconfig_path = previous_path
      ENV["VIDEO_PLATFORM_API_BASE_URL"] = previous_url
    end
  end

  test "reads and validates the player base URL from private configuration" do
    previous_path = Rails.configuration.x.appconfig_path
    previous_url = ENV.delete("VIDEO_PLATFORM_PLAYER_BASE_URL")
    Dir.mktmpdir do |root|
      path = File.join(root, "appconfig.env")
      Rails.configuration.x.appconfig_path = path
      File.write(path, "VIDEO_PLATFORM_PLAYER_BASE_URL='https://configured.example/player/'\n")
      assert_equal "https://configured.example/player", VideoPlatformApiClient.configured_player_base_url
      ENV["VIDEO_PLATFORM_PLAYER_BASE_URL"] = "https://override.example/embed"
      assert_equal "https://override.example/embed", VideoPlatformApiClient.configured_player_base_url
      ENV.delete("VIDEO_PLATFORM_PLAYER_BASE_URL")
      [ "http://insecure.example", "https://user:pass@example.com/embed", "https://example.com/embed?key=secret", "https://example.com/#fragment", "$VARIABLE" ].each do |url|
        File.write(path, "VIDEO_PLATFORM_PLAYER_BASE_URL='#{url}'\n")
        error = assert_raises(VideoPlatformApiClient::Error) { VideoPlatformApiClient.configured_player_base_url }
        assert_match(/VIDEO_PLATFORM_PLAYER_BASE_URL/, error.message)
      end
      File.write(path, "")
      assert_raises(VideoPlatformApiClient::Error) { VideoPlatformApiClient.configured_player_base_url }
    end
  ensure
    Rails.configuration.x.appconfig_path = previous_path
    ENV["VIDEO_PLATFORM_PLAYER_BASE_URL"] = previous_url
  end

  test "logs responses without the key and keeps quota totals after pruning logs" do
    transport = ->(uri, key) {
      assert_equal "video-platform.example", uri.host
      assert_equal "/api/v3/channels", uri.path
      assert_not_includes uri.to_s, key
      { status: 403, headers: { "content-type" => "application/json" }, body: %({"error":"#{key}"}) }
    }
    client = VideoPlatformApiClient.new(user: @user, api_key: "fake-private-key", transport: transport)
    error = assert_raises(VideoPlatformApiClient::Error) { client.call("channels.list", { part: "snippet" }) }
    assert_match(/HTTP 403/, error.message)
    assert_not_includes client.last_log.response_body, "fake-private-key"
    assert_not_includes client.last_log.request_url, "fake-private-key"
    assert_equal 1, VideoPlatformQuotaDay.find_by!(day: VideoPlatformQuotaDay.today).units
    ApiRequestLog.delete_all
    assert_equal 1, VideoPlatformQuotaDay.find_by!(day: VideoPlatformQuotaDay.today).units
  end

  test "validates parameters and enforces the separate search quota before transport" do
    calls = 0
    transport = ->(*) { calls += 1; { status: 200, body: '{"items":[]}' } }
    client = VideoPlatformApiClient.new(user: @user, api_key: "fake-key", transport: transport)
    assert_raises(VideoPlatformApiClient::Error) { client.call("channels.list", { part: "snippet", key: "bad" }) }
    assert_raises(VideoPlatformApiClient::Error) { client.call("videos.list", { part: "snippet", maxResults: "51" }) }
    assert_raises(VideoPlatformApiClient::Error) { client.call("channels.list", { part: "snippet", forHandle: "fake-key" }) }
    VideoPlatformQuotaDay.create!(day: VideoPlatformQuotaDay.today, searches: 100)
    assert_raises(VideoPlatformApiClient::Error) { client.call("search.list", { part: "snippet", q: "test" }) }
    assert_equal 0, calls
  end

  test "sends the API key in a header to the fixed HTTPS host" do
    response = Object.new
    response.define_singleton_method(:code) { "200" }
    response.define_singleton_method(:to_hash) { { "content-type" => [ "application/json" ] } }
    response.define_singleton_method(:read_body) { |&block| block.call('{"items":[]}') }
    http = Object.new
    http.singleton_class.attr_accessor :use_ssl, :open_timeout, :read_timeout
    http.define_singleton_method(:start) { |&block| block.call(self) }
    http.define_singleton_method(:request) do |request, &block|
      raise "Key not in header" unless request["x-goog-api-key"] == "fake-key"
      raise "Key in URL" if request.path.include?("fake-key")
      block.call(response)
    end

    factory = ->(host, port) {
      assert_equal "video-platform.example", host
      assert_equal 443, port
      http
    }
    client = VideoPlatformApiClient.new(user: @user, api_key: "fake-key", http_factory: factory)
    assert_equal({ "items" => [] }, client.call("channels.list", { part: "snippet" }))
    assert http.use_ssl
    assert_not_includes client.last_log.request_url, "fake-key"
  end

  test "decodes split UTF-8 response bytes before storing and parsing them" do
    body = %({"title":"Braves — ¡Vamos!","key":"fake-key"}).b
    split = body.index("\xE2".b) + 1
    response = Object.new
    response.define_singleton_method(:code) { "200" }
    response.define_singleton_method(:to_hash) { { "content-type" => [ "application/json" ] } }
    response.define_singleton_method(:read_body) { |&block| block.call(body.byteslice(0, split)); block.call(body.byteslice(split..)) }
    http = Object.new
    http.singleton_class.attr_accessor :use_ssl, :open_timeout, :read_timeout
    http.define_singleton_method(:start) { |&block| block.call(self) }
    http.define_singleton_method(:request) { |_, &block| block.call(response) }
    client = VideoPlatformApiClient.new(user: @user, api_key: "fake-key", http_factory: ->(_, _) { http })

    assert_equal({ "title" => "Braves — ¡Vamos!", "key" => "[REDACTED]" }, client.call("channels.list", { part: "snippet" }))
    assert_includes client.last_log.reload.response_body, "Braves — ¡Vamos!"
    assert_not_includes client.last_log.response_body, "fake-key"
  end

  test "records and reports invalid UTF-8 without storing the response bytes" do
    transport = ->(*) { { status: 200, body: "{\"value\":\"\xFF fake-key\"}".b } }
    client = VideoPlatformApiClient.new(user: @user, api_key: "fake-key", transport: transport)

    error = assert_raises(VideoPlatformApiClient::Error) { client.call("channels.list", { part: "snippet" }) }
    assert_match(/invalid UTF-8/, error.message)
    assert_equal "Response contained invalid UTF-8.", client.last_log.reload.response_body
    assert_equal 1, VideoPlatformQuotaDay.find_by!(day: VideoPlatformQuotaDay.today).units
  end

  test "records and reports invalid UTF-8 response headers" do
    transport = ->(*) { { status: 200, headers: { "content-type" => "\xFF fake-key".b }, body: "{}" } }
    client = VideoPlatformApiClient.new(user: @user, api_key: "fake-key", transport: transport)

    error = assert_raises(VideoPlatformApiClient::Error) { client.call("channels.list", { part: "snippet" }) }
    assert_match(/invalid UTF-8 header/, error.message)
    assert_equal "[Invalid UTF-8 header]", client.last_log.reload.response_headers.fetch("content-type")
  end

  test "Shorts classification only accepts a successful page or a matching watch redirect" do
    response = Net::HTTPOK.new("1.1", "200", "OK")
    http = Object.new
    http.singleton_class.attr_accessor :use_ssl, :open_timeout, :read_timeout
    http.define_singleton_method(:start) { |&block| block.call(self) }
    http.define_singleton_method(:request) { |_| response }
    classifier = VideoPlatformShortsClassifier.new(http_factory: ->(_, _) { http })
    assert classifier.short?("a" * 11)

    response = Net::HTTPFound.new("1.1", "302", "Found")
    response["location"] = "/watch?v=#{'a' * 11}"
    assert_not classifier.short?("a" * 11)

    response["location"] = "https://example.com/watch?v=#{'a' * 11}"
    assert_raises(VideoPlatformApiClient::Error) { classifier.short?("a" * 11) }
  end

  test "imports a full 50 video batch and classifies Shorts concurrently" do
    channel_id = "UC" + "z" * 22
    playlist_id = "UU" + "z" * 22
    ids = 50.times.map { |i| format("v%010d", i) }
    transport = ->(uri, _) {
      data = case uri.path
      when "/api/v3/channels"
        { items: [ { id: channel_id, snippet: { title: "Test channel" }, contentDetails: { relatedPlaylists: { uploads: playlist_id } } } ] }
      when "/api/v3/playlistItems"
        { items: ids.map { |id| { contentDetails: { videoId: id } } } }
      when "/api/v3/videos"
        assert_equal ids.join(","), URI.decode_www_form(uri.query).to_h.fetch("id")
        { items: ids.each_with_index.map { |id, index| {
          id: id, snippet: { channelId: channel_id, title: id, publishedAt: "2026-01-01T00:00:00Z" },
          contentDetails: { duration: index.even? ? "PT30S" : "PT181S" }, status: { embeddable: true }
        } } }
      else
        raise "Unexpected endpoint"
      end
      { status: 200, body: JSON.generate(data) }
    }
    mutex = Mutex.new
    active_checks = 0
    maximum_active_checks = 0
    classifier = Object.new
    classifier.define_singleton_method(:short?) do |_|
      mutex.synchronize do
        active_checks += 1
        maximum_active_checks = [ maximum_active_checks, active_checks ].max
      end
      sleep 0.02
      mutex.synchronize { active_checks -= 1 }
      false
    end
    client = VideoPlatformApiClient.new(user: @user, api_key: "fake-key", transport: transport)
    channel = VideoPlatformChannelSync.new(user: @user, client: client, classifier: classifier).by_handle("@example")
    assert_equal 50, channel.videos.where(embeddable: true, is_short: false).count
    assert_operator maximum_active_checks, :>, 1
    assert_operator maximum_active_checks, :<=, VideoPlatformChannelSync::SHORTS_CLASSIFICATION_CONCURRENCY
    assert_equal 3, VideoPlatformQuotaDay.find_by!(day: VideoPlatformQuotaDay.today).units
    assert_equal 3, ApiRequestLog.count
  end

  test "network failures are logged and surfaced without refunding local quota" do
    transport = ->(*) { raise Net::ReadTimeout }
    client = VideoPlatformApiClient.new(user: @user, api_key: "fake-key", transport: transport)
    assert_raises(VideoPlatformApiClient::Error) { client.call("channels.list", { part: "snippet" }) }
    assert_nil client.last_log.http_status
    assert_equal "Network request failed.", client.last_log.response_body
    assert_equal 1, VideoPlatformQuotaDay.find_by!(day: VideoPlatformQuotaDay.today).units
  end

  test "imports latest videos and hides missing or unembeddable videos on resync" do
    channel_id = "UC" + "a" * 22
    playlist_id = "UU" + "a" * 22
    short_id = "a" * 11
    episode_id = "b" * 11
    hidden_id = "c" * 11
    channel = {
      "id" => channel_id,
      "snippet" => { "title" => "Example channel", "customUrl" => "@example" },
      "contentDetails" => { "relatedPlaylists" => { "uploads" => playlist_id } }
    }
    video = ->(id, duration, embeddable) {
      {
        "id" => id,
        "snippet" => { "channelId" => channel_id, "title" => id, "publishedAt" => "2026-01-01T12:00:00Z" },
        "contentDetails" => { "duration" => duration },
        "status" => { "embeddable" => embeddable }
      }
    }
    responses = {
      "channels.list" => { "items" => [ channel ] },
      "playlistItems.list" => { "items" => [ short_id, episode_id, hidden_id ].map { |id| { "contentDetails" => { "videoId" => id } } } },
      "videos.list" => { "items" => [ video.call(short_id, "PT3M", true), video.call(episode_id, "PT3M1S", true), video.call(hidden_id, "PT30S", false) ] }
    }
    calls = []
    client = Object.new
    client.define_singleton_method(:call) { |endpoint, params| calls << [ endpoint, params ]; responses.fetch(endpoint) }
    classifier = Object.new
    classifier.define_singleton_method(:short?) { |id| id == short_id }
    sync = VideoPlatformChannelSync.new(user: @user, client: client, classifier: classifier)
    imported = sync.by_handle("@example")

    assert @user.channels.include?(imported)
    assert imported.videos.find_by!(video_platform_video_id: short_id).is_short?
    assert_not imported.videos.find_by!(video_platform_video_id: episode_id).is_short?
    assert_not imported.videos.find_by!(video_platform_video_id: hidden_id).embeddable?
    assert_equal %w[channels.list playlistItems.list videos.list], calls.map(&:first)

    responses["videos.list"] = { "items" => [ video.call(episode_id, "PT3M1S", true) ] }
    @user.user_channels.find_by!(channel: imported).update!(active: false)
    sync.by_channel(imported)
    assert_not @user.user_channels.find_by!(channel: imported).active?
    assert_not imported.videos.find_by!(video_platform_video_id: short_id).embeddable?
    assert imported.videos.find_by!(video_platform_video_id: episode_id).embeddable?
    sync.by_handle("@example")
    assert @user.user_channels.find_by!(channel: imported).active?
  end

  test "skips playlist videos owned by other channels without changing them" do
    channel_id = "UC" + "a" * 22
    other_channel = Channel.create!(video_platform_channel_id: "UC" + "b" * 22, title: "Other")
    other_video = other_channel.videos.create!(video_platform_video_id: "b" * 11, title: "Other video", embeddable: true)
    own_video = {
      "id" => "a" * 11,
      "snippet" => { "channelId" => channel_id, "title" => "Own video", "publishedAt" => "2026-01-01T12:00:00Z" },
      "contentDetails" => { "duration" => "PT181S" },
      "status" => { "embeddable" => true }
    }
    foreign_video = { "id" => other_video.video_platform_video_id, "snippet" => { "channelId" => other_channel.video_platform_channel_id } }
    responses = {
      "channels.list" => { "items" => [ {
        "id" => channel_id, "snippet" => { "title" => "Example" },
        "contentDetails" => { "relatedPlaylists" => { "uploads" => "UU" + "a" * 22 } }
      } ] },
      "playlistItems.list" => { "items" => [ own_video, foreign_video ].map { |video| { "contentDetails" => { "videoId" => video.fetch("id") } } } },
      "videos.list" => { "items" => [ own_video, foreign_video ] }
    }
    client = Object.new
    client.define_singleton_method(:call) { |endpoint, _| responses.fetch(endpoint) }
    sync = VideoPlatformChannelSync.new(user: @user, client: client)

    channel = sync.by_handle("@example")
    assert_equal 1, sync.skipped_video_count
    assert_equal [ own_video["id"] ], channel.videos.pluck(:video_platform_video_id)
    assert_equal other_channel.id, other_video.reload.channel_id
    assert other_video.embeddable?
    assert_equal "Other video", other_video.title

    responses["videos.list"] = { "items" => [ own_video ] }
    sync.by_handle("@example")
    assert_equal 0, sync.skipped_video_count
  end

  test "rejects unexpected videos and invalid video channel IDs" do
    channel_id = "UC" + "a" * 22
    video = { "id" => "b" * 11, "snippet" => { "channelId" => "UC" + "b" * 22 } }
    responses = {
      "channels.list" => { "items" => [ {
        "id" => channel_id, "snippet" => { "title" => "Example" },
        "contentDetails" => { "relatedPlaylists" => { "uploads" => "UU" + "a" * 22 } }
      } ] },
      "playlistItems.list" => { "items" => [ { "contentDetails" => { "videoId" => "a" * 11 } } ] },
      "videos.list" => { "items" => [ video ] }
    }
    client = Object.new
    client.define_singleton_method(:call) { |endpoint, _| responses.fetch(endpoint) }
    sync = VideoPlatformChannelSync.new(user: @user, client: client)

    error = assert_raises(VideoPlatformApiClient::Error) { sync.by_handle("@example") }
    assert_match(/unexpected video/, error.message)
    video["id"] = "a" * 11
    video["snippet"]["channelId"] = nil
    error = assert_raises(VideoPlatformApiClient::Error) { sync.by_handle("@example") }
    assert_match(/invalid video channel ID/, error.message)
    assert_empty @user.channels
  end

  test "a failed Shorts check does not partially change the library" do
    existing = Channel.create!(video_platform_channel_id: "UC" + "a" * 22, title: "Existing")
    client = Object.new
    channel = {
      "id" => existing.video_platform_channel_id, "snippet" => { "title" => "Changed" },
      "contentDetails" => { "relatedPlaylists" => { "uploads" => "UU" + "a" * 22 } }
    }
    responses = {
      "channels.list" => { "items" => [ channel ] },
      "playlistItems.list" => { "items" => [ { "contentDetails" => { "videoId" => "a" * 11 } } ] },
      "videos.list" => { "items" => [ {
        "id" => "a" * 11, "snippet" => { "channelId" => existing.video_platform_channel_id, "title" => "Video", "publishedAt" => "2026-01-01T00:00:00Z" },
        "contentDetails" => { "duration" => "PT30S" }, "status" => { "embeddable" => true }
      } ] }
    }
    client.define_singleton_method(:call) { |endpoint, _| responses.fetch(endpoint) }
    classifier = Object.new
    classifier.define_singleton_method(:short?) { |_| raise VideoPlatformApiClient::Error, "Shorts check failed." }

    assert_raises(VideoPlatformApiClient::Error) { VideoPlatformChannelSync.new(user: @user, client: client, classifier: classifier).by_handle("@example") }
    assert_equal "Existing", existing.reload.title
    assert_empty existing.videos
    assert_empty @user.channels
  end
end
