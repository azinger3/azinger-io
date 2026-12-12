require "net/http"
require "json"

class VideoPlatformApiClient
  class Error < StandardError; end
  class ResponseTooLarge < Error; end

  attr_reader :last_log

  ENDPOINTS = {
    "channels.list" => [ "channels", %w[part forHandle id maxResults pageToken] ],
    "playlistItems.list" => [ "playlistItems", %w[part playlistId maxResults pageToken] ],
    "videos.list" => [ "videos", %w[part id maxResults pageToken] ],
    "search.list" => [ "search", %w[part channelId q type maxResults pageToken] ]
  }.freeze
  MAX_BODY_SIZE = 2.megabytes

  def initialize(user:, api_key: nil, transport: nil, http_factory: nil)
    @user = user
    @api_key = api_key || self.class.configured_key
    raise Error, "VIDEO_PLATFORM_API_KEY is missing." if @api_key.blank?
    raise Error, "VIDEO_PLATFORM_API_KEY has an invalid format." unless @api_key.match?(/\A[A-Za-z0-9_-]+\z/)
    @base_url = self.class.configured_base_url
    @transport = transport || method(:request)
    @http_factory = http_factory || ->(host, port) { Net::HTTP.new(host, port, nil) }
  end

  def self.configured_key
    path = Rails.configuration.x.keyvault_path
    key = ENV["VIDEO_PLATFORM_API_KEY"].presence || ENV["YOUTUBE_API_KEY"].presence ||
      read_literal(path, "VIDEO_PLATFORM_API_KEY") || read_literal(path, "YOUTUBE_API_KEY")
    raise Error, "VIDEO_PLATFORM_API_KEY is missing from the environment or private keyvault.env file." if key.blank?
    raise Error, "VIDEO_PLATFORM_API_KEY has an invalid format." unless key.match?(/\A[A-Za-z0-9_-]+\z/)

    key
  end

  def self.configured_base_url
    configured_https_url("VIDEO_PLATFORM_API_BASE_URL")
  end

  def self.configured_player_base_url
    configured_https_url("VIDEO_PLATFORM_PLAYER_BASE_URL")
  end

  def self.configured_https_url(name)
    value = ENV[name].presence || read_literal(Rails.configuration.x.appconfig_path, name)
    raise Error, "#{name} is missing from the environment or private appconfig.env file." if value.blank?

    uri = URI.parse(value)
    unless uri.is_a?(URI::HTTPS) && uri.host.present? && uri.port.between?(1, 65_535) &&
      uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil?
      raise Error, "#{name} must be an HTTPS URL without credentials, query, or fragment."
    end
    uri.to_s.sub(%r{/+\z}, "")
  rescue URI::InvalidURIError
    raise Error, "#{name} must be a valid HTTPS URL."
  end
  private_class_method :configured_https_url

  def self.read_literal(path, name)
    value = nil
    pattern = /\A\s*(?:export\s+)?#{Regexp.escape(name)}\s*=/
    assignment = /\A\s*(?:export\s+)?#{Regexp.escape(name)}\s*=\s*(?:"([^"\r\n]*)"|'([^'\r\n]*)'|([^\s#]*))\s*(?:#.*)?\z/
    File.foreach(path) do |line|
      next unless line.match?(pattern)

      raise Error, "#{name} is defined more than once in the private configuration file." unless value.nil?
      match = line.match(assignment)
      raise Error, "#{name} has an invalid format in the private configuration file." unless match
      value = match.captures.compact.first
    end
    value
  rescue Errno::ENOENT
    nil
  rescue Errno::EACCES, Errno::EISDIR
    raise Error, "Unable to read the private configuration file for #{name}."
  end
  private_class_method :read_literal

  def call(endpoint, params)
    resource, allowed = ENDPOINTS.fetch(endpoint) { raise Error, "Unsupported video platform endpoint." }
    params = params.stringify_keys.reject { |_, value| value.blank? }
    raise Error, "Unsupported request parameter." if (params.keys - allowed).any?
    raise Error, "The part parameter is required." if params["part"].blank?
    raise Error, "Request parameter is too long." if params.any? { |key, value| !value.is_a?(String) || value.length > (key == "id" ? 600 : 500) }
    raise Error, "Remove the API key from request parameters; it is supplied automatically." if params.values.any? { |value| value.include?(@api_key) }
    if params["maxResults"].present? && (!params["maxResults"].match?(/\A\d+\z/) || !params["maxResults"].to_i.between?(1, 50))
      raise Error, "maxResults must be between 1 and 50."
    end
    uri = URI.parse(@base_url)
    uri.path = "#{uri.path}/#{resource}"
    uri.query = URI.encode_www_form(params)
    VideoPlatformQuotaDay.reserve!(endpoint)
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    begin
      response = @transport.call(uri, @api_key)
    rescue ResponseTooLarge
      log_request(endpoint, uri, params, nil, {}, "Response exceeded the size limit.", start)
      raise Error, "Video platform response exceeded the size limit."
    rescue Net::OpenTimeout, Net::ReadTimeout, Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, SocketError, IOError, SystemCallError, OpenSSL::SSL::SSLError
      log_request(endpoint, uri, params, nil, {}, "Network request failed.", start)
      raise Error, "Could not reach the video platform. Check network connectivity and try again."
    end
    status = response.fetch(:status)
    body = response.fetch(:body).to_s.dup.force_encoding(Encoding::UTF_8)
    unless body.valid_encoding?
      log_request(endpoint, uri, params, status, {}, "Response contained invalid UTF-8.", start)
      raise Error, "Video platform returned invalid UTF-8; see request history for details."
    end
    body = body.gsub(@api_key, "[REDACTED]")
    invalid_header = false
    headers = response.fetch(:headers, {}).slice("content-type", "date").transform_values do |value|
      value = value.to_s.dup.force_encoding(Encoding::UTF_8)
      if value.valid_encoding?
        value.gsub(@api_key, "[REDACTED]")
      else
        invalid_header = true
        "[Invalid UTF-8 header]"
      end
    end
    log_request(endpoint, uri, params, status, headers, body, start)
    raise Error, "Video platform returned an invalid UTF-8 header; see request history for details." if invalid_header
    raise Error, "Video platform returned HTTP #{status}; see request history for details." unless status.between?(200, 299)

    json = JSON.parse(body)
    raise Error, "Video platform returned an unexpected response." unless json.is_a?(Hash)
    json
  rescue JSON::ParserError
    raise Error, "Video platform returned invalid JSON; see request history for details."
  end

  private

  def request(uri, key)
    http = @http_factory.call(uri.host, uri.port)
    http.use_ssl = true
    http.open_timeout = 5
    http.read_timeout = 15
    request = Net::HTTP::Get.new(uri)
    request["x-goog-api-key"] = key
    response = nil
    body = +""
    http.start do |connection|
      connection.request(request) do |result|
        response = result
        result.read_body do |chunk|
          raise ResponseTooLarge if body.bytesize + chunk.bytesize > MAX_BODY_SIZE
          body << chunk
        end
      end
    end
    { status: response.code.to_i, headers: response.to_hash.transform_values(&:first), body: body }
  end

  def log_request(endpoint, uri, params, status, headers, body, start)
    safe_params = params.transform_values { |value| value.gsub(@api_key, "[REDACTED]") }
    safe_uri = uri.dup
    safe_uri.query = URI.encode_www_form(safe_params)
    @last_log = ApiRequestLog.create!(
      triggered_by_user: @user, endpoint: endpoint, request_url: safe_uri.to_s,
      query_params: safe_params, http_status: status, quota_cost: 1,
      response_headers: headers, response_body: body,
      duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start) * 1000).round
    )
    ApiRequestLog.prune!
  end
end
