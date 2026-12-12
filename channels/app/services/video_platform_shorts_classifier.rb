require "net/http"

class VideoPlatformShortsClassifier
  def initialize(http_factory: nil)
    @http_factory = http_factory || ->(host, port) { Net::HTTP.new(host, port, nil) }
  end

  def short?(video_id)
    raise VideoPlatformApiClient::Error, "Invalid video platform video ID." unless video_id.match?(/\A[A-Za-z0-9_-]{11}\z/)

    uri = URI::HTTPS.build(host: "www.youtube.com", path: "/shorts/#{video_id}")
    http = @http_factory.call(uri.host, uri.port)
    http.use_ssl = true
    http.open_timeout = 5
    http.read_timeout = 10
    response = http.start { |connection| connection.request(Net::HTTP::Head.new(uri)) }
    return true if response.code.to_i == 200

    if response.is_a?(Net::HTTPRedirection) && response["location"]
      destination = URI.join(uri, response["location"])
      query = URI.decode_www_form(destination.query.to_s).to_h
      return false if %w[www.youtube.com youtube.com].include?(destination.host) &&
        destination.path == "/watch" && query["v"] == video_id
    end
    raise VideoPlatformApiClient::Error, "Could not classify a short video (HTTP #{response.code})."
  rescue Net::OpenTimeout, Net::ReadTimeout, Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, SocketError, IOError, SystemCallError, OpenSSL::SSL::SSLError, URI::InvalidURIError
    raise VideoPlatformApiClient::Error, "Could not check whether a video is a Short. Try again later."
  end
end
