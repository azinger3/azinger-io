module ApplicationHelper
  def pretty_api_response(body)
    JSON.pretty_generate(JSON.parse(body.to_s))
  rescue JSON::ParserError
    body.to_s
  end

  def channel_avatar_url(channel)
    url = channel.avatar_url.to_s
    url if url.start_with?("https://yt3.ggpht.com/", "https://yt3.googleusercontent.com/")
  end
end
