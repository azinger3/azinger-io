module ApplicationHelper
  def environment_label
    Rails.env.production? ? "FAMILY FIRST" : "LOCAL PREVIEW"
  end

  def pretty_api_response(body)
    JSON.pretty_generate(JSON.parse(body.to_s))
  rescue JSON::ParserError
    body.to_s
  end

  def channel_avatar_url(channel)
    url = channel.avatar_url.to_s
    url if url.start_with?("https://yt3.ggpht.com/", "https://yt3.googleusercontent.com/")
  end

  def video_thumbnail_url(video)
    url = video.thumbnail_url.to_s
    return unless url.start_with?("https://i.ytimg.com/")

    if video.is_short?
      url.sub(%r{\A(https://i\.ytimg\.com/vi/[A-Za-z0-9_-]{11}/)(?:hqdefault|default)\.jpg\z}, '\1mqdefault.jpg')
    else
      url
    end
  end
end
