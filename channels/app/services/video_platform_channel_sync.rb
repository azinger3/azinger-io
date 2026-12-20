require "time"

class VideoPlatformChannelSync
  SHORTS_CLASSIFICATION_CONCURRENCY = 5

  attr_reader :skipped_video_count

  def initialize(user:, client: VideoPlatformApiClient.new(user: user), classifier: VideoPlatformShortsClassifier.new)
    @user = user
    @client = client
    @classifier = classifier
    @skipped_video_count = 0
  end

  def by_handle(handle)
    handle = handle.to_s.strip
    raise VideoPlatformApiClient::Error, "Enter a video platform handle, such as @example." unless handle.match?(/\A@?[\p{L}\p{N}_.-]{3,100}\z/)

    response = @client.call("channels.list", { part: "snippet,contentDetails", forHandle: handle })
    from_channel_response(response)
  end

  def by_id(id)
    raise VideoPlatformApiClient::Error, "Invalid channel ID." unless id.is_a?(String) && id.match?(/\AUC[A-Za-z0-9_-]{22}\z/)

    from_channel_response(@client.call("channels.list", { part: "snippet,contentDetails", id: id }))
  end

  def from_channel_response(response, activate: true)
    raise VideoPlatformApiClient::Error, "The video platform returned incomplete channel information." unless response.is_a?(Hash)
    items = response.fetch("items")
    raise VideoPlatformApiClient::Error, "The video platform returned incomplete channel information." unless items.is_a?(Array)
    item = items.first
    raise VideoPlatformApiClient::Error, "No public channel was found for that handle." unless item

    sync_item(item, activate: activate)
  rescue KeyError, TypeError
    raise VideoPlatformApiClient::Error, "The video platform returned incomplete channel information."
  end

  def by_channel(channel)
    raise VideoPlatformApiClient::Error, "Sample channels cannot be synced." unless channel.video_platform_channel_id.match?(/\AUC[A-Za-z0-9_-]{22}\z/)

    response = @client.call("channels.list", { part: "snippet,contentDetails", id: channel.video_platform_channel_id })
    from_channel_response(response, activate: false)
  rescue KeyError, TypeError
    raise VideoPlatformApiClient::Error, "The video platform returned incomplete channel information."
  end

  private

  def sync_item(item, activate:)
    @skipped_video_count = 0
    raise VideoPlatformApiClient::Error, "The video platform returned incomplete channel information." unless item.is_a?(Hash)
    channel_id = item.fetch("id")
    playlist_id = object!(object!(item.fetch("contentDetails")).fetch("relatedPlaylists")).fetch("uploads")
    snippet = item.fetch("snippet")
    raise VideoPlatformApiClient::Error, "The video platform returned an invalid channel or playlist ID." unless
      channel_id.is_a?(String) && playlist_id.is_a?(String) &&
      channel_id.match?(/\AUC[A-Za-z0-9_-]{22}\z/) && playlist_id.match?(/\AUU[A-Za-z0-9_-]{22}\z/)
    snippet = object!(snippet)
    raise VideoPlatformApiClient::Error, "The video platform returned an invalid channel title." unless snippet["title"].is_a?(String) && snippet["title"].present?

    playlist = @client.call("playlistItems.list", { part: "contentDetails", playlistId: playlist_id, maxResults: "50" })
    ids = array!(playlist.fetch("items")).map { |entry| object!(object!(entry).fetch("contentDetails")).fetch("videoId") }.uniq
    raise VideoPlatformApiClient::Error, "The video platform returned an invalid video ID." unless ids.length <= 50 && ids.all? { |id| id.is_a?(String) && id.match?(/\A[A-Za-z0-9_-]{11}\z/) }

    items = ids.empty? ? [] : array!(@client.call("videos.list", { part: "snippet,contentDetails,status", id: ids.join(",") }).fetch("items"))
    videos = items.filter_map { |video| video_attributes(video, channel_id, ids) }
    classify_shorts(videos)

    Channel.transaction do
      channel = Channel.find_or_initialize_by(video_platform_channel_id: channel_id)
      channel.update!(
        title: snippet.fetch("title"), handle: snippet["customUrl"],
        uploads_playlist_id: playlist_id, avatar_url: snippet.dig("thumbnails", "default", "url"),
        last_synced_at: Time.current
      )
      subscription = UserChannel.find_or_initialize_by(user: @user, channel: channel)
      subscription.position = (@user.user_channels.maximum(:position) || -1) + 1 if subscription.new_record?
      subscription.active = true if activate
      subscription.save!
      channel.videos.where(video_platform_video_id: ids - videos.map { |video| video.fetch(:video_platform_video_id) }).update_all(embeddable: false)
      videos.each do |attributes|
        video = Video.find_or_initialize_by(video_platform_video_id: attributes.fetch(:video_platform_video_id))
        raise VideoPlatformApiClient::Error, "A video is already associated with another channel." if video.persisted? && video.channel_id != channel.id
        video.update!(attributes.merge(channel: channel))
      end
      channel
    end
  rescue KeyError, TypeError
    raise VideoPlatformApiClient::Error, "The video platform returned incomplete channel or video information."
  end

  def video_attributes(item, channel_id, requested_ids)
    item = object!(item)
    id = item.fetch("id")
    snippet = object!(item.fetch("snippet"))
    raise VideoPlatformApiClient::Error, "The video platform returned an unexpected video." unless requested_ids.include?(id)
    owner_id = snippet.fetch("channelId")
    raise VideoPlatformApiClient::Error, "The video platform returned an invalid video channel ID." unless owner_id.is_a?(String) && owner_id.match?(/\AUC[A-Za-z0-9_-]{22}\z/)
    if owner_id != channel_id
      @skipped_video_count += 1
      return
    end
    status = object!(item.fetch("status"))
    embeddable = status.fetch("embeddable")
    raise VideoPlatformApiClient::Error, "The video platform returned an invalid embeddability status." unless [ true, false ].include?(embeddable)

    duration = parse_duration(object!(item.fetch("contentDetails")).fetch("duration"))
    raise VideoPlatformApiClient::Error, "The video platform returned an invalid video title." unless snippet["title"].is_a?(String) && snippet["title"].present?
    {
      video_platform_video_id: id, title: snippet.fetch("title"),
      thumbnail_url: snippet.dig("thumbnails", "high", "url") || snippet.dig("thumbnails", "default", "url"),
      published_at: Time.iso8601(snippet.fetch("publishedAt")), duration_seconds: duration,
      embeddable: embeddable, is_short: false
    }
  rescue ArgumentError
    raise VideoPlatformApiClient::Error, "The video platform returned invalid video metadata."
  end

  def classify_shorts(videos)
    candidates = videos.select { |video| video.fetch(:embeddable) && video.fetch(:duration_seconds) <= 180 }
    candidates.each_slice(SHORTS_CLASSIFICATION_CONCURRENCY) do |batch|
      threads = batch.map do |video|
        Thread.new do
          begin
            @classifier.short?(video.fetch(:video_platform_video_id))
          rescue StandardError => error
            error
          end
        end
      end
      threads.each(&:join)
      results = threads.map(&:value)
      error = results.find { |result| result.is_a?(StandardError) }
      raise error if error

      batch.zip(results).each { |video, is_short| video[:is_short] = is_short }
    end
  end

  def parse_duration(value)
    match = value.is_a?(String) && value.match(/\AP(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?\z/)
    raise VideoPlatformApiClient::Error, "The video platform returned an invalid video duration." unless match && match.captures.any?

    days, hours, minutes, seconds = match.captures.map(&:to_i)
    days * 86_400 + hours * 3600 + minutes * 60 + seconds
  end

  def object!(value)
    raise VideoPlatformApiClient::Error, "The video platform returned incomplete metadata." unless value.is_a?(Hash)
    value
  end

  def array!(value)
    raise VideoPlatformApiClient::Error, "The video platform returned incomplete metadata." unless value.is_a?(Array)
    value
  end
end
