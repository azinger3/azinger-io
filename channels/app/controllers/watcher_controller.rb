require "ipaddr"

class WatcherController < ApplicationController
  REQUEST_PRESETS = {
    "channels.list" => {
      label: "Channel details", description: "Look up the Braves channel",
      params: { "part" => "snippet,contentDetails", "forHandle" => "@braves" }
    },
    "playlistItems.list" => {
      label: "Playlist uploads", description: "List Braves channel uploads",
      params: { "part" => "snippet,contentDetails", "playlistId" => "UUNWnkblY5_kmf4OQ9l0LgnA", "maxResults" => "5" }
    },
    "videos.list" => {
      label: "Video details", description: "Look up a Braves video",
      params: { "part" => "snippet,contentDetails,statistics", "id" => "snUTxD2peQk" }
    },
    "search.list" => {
      label: "Search videos", description: "Search within the Braves channel",
      params: { "part" => "snippet", "channelId" => "UCNWnkblY5_kmf4OQ9l0LgnA", "q" => "Braves", "type" => "video", "maxResults" => "5" }
    }
  }.freeze

  before_action :require_local_preview
  before_action :load_preview_user
  before_action :require_admin, only: %i[admin video_platform_request import_request sync_channel]

  def index
    @channels = @user.user_channels.where(active: true).order(:position, :id).includes(:channel).map(&:channel)
    @selected_channel = @channels.find { |channel| channel.id.to_s == params[:channel] }
    scope = Video.includes(:channel).where(channel_id: @selected_channel ? [ @selected_channel.id ] : @channels.map(&:id), embeddable: true)
    @shorts = scope.where(is_short: true).order(published_at: :desc)
    @episodes = scope.where(is_short: false).order(published_at: :desc)
  end

  def settings
    @subscriptions = @user.user_channels.includes(:channel).order(:position, :id)
  end

  def add_channel
    channel = VideoPlatformChannelSync.new(user: @user).by_handle(params[:handle])
    redirect_to channels_settings_path, notice: "Added and synced #{channel.title}.", status: :see_other
  rescue VideoPlatformApiClient::Error => error
    redirect_to channels_settings_path, alert: error.message, status: :see_other
  end

  def update_settings
    selected_ids = Array(params[:channel_ids]).map(&:to_s)
    @user.user_channels.find_each do |subscription|
      subscription.update!(active: selected_ids.include?(subscription.channel_id.to_s))
    end
    redirect_to channels_settings_path, notice: "Your channel choices were saved.", status: :see_other
  end

  def admin
    @quota = VideoPlatformQuotaDay.find_by(day: VideoPlatformQuotaDay.today)
    @logs = ApiRequestLog.order(id: :desc)
    @logs = @logs.where(endpoint: params[:endpoint]) if VideoPlatformApiClient::ENDPOINTS.key?(params[:endpoint])
    @logs = @logs.limit(200)
    @selected_log = ApiRequestLog.find_by(id: params[:request]) if params[:request].present?
    @replay = ApiRequestLog.find_by(id: params[:replay]) if params[:replay].present?
    @active_log = @replay || @selected_log
    @active_endpoint = if REQUEST_PRESETS.key?(@active_log&.endpoint)
      @active_log.endpoint
    elsif REQUEST_PRESETS.key?(params[:preset])
      params[:preset]
    else
      "channels.list"
    end
    @request_params = @active_log&.endpoint == @active_endpoint ? (@active_log.query_params || {}) : REQUEST_PRESETS.fetch(@active_endpoint)[:params]
    @cached_channels = @user.channels.where.not(uploads_playlist_id: nil).order(:title)
    begin
      @video_platform_api_base_url = VideoPlatformApiClient.configured_base_url
    rescue VideoPlatformApiClient::Error => error
      flash.now[:alert] ||= error.message
    end
  end

  def video_platform_request
    client = VideoPlatformApiClient.new(user: @user)
    input = params.fetch(:video_platform, ActionController::Parameters.new).permit(:part, :forHandle, :id, :playlistId, :channelId, :maxResults, :pageToken, :q, :type).to_h
    client.call(params[:endpoint].to_s, input)
    redirect_to channels_admin_path(request: client.last_log.id), notice: "Request completed.", status: :see_other
  rescue VideoPlatformApiClient::Error => error
    redirect_to channels_admin_path(request: client&.last_log&.id, preset: params[:endpoint]), alert: error.message, status: :see_other
  end

  def sync_channel
    channel = @user.channels.find(params[:id])
    VideoPlatformChannelSync.new(user: @user).by_channel(channel)
    redirect_to channels_admin_path, notice: "Synced #{channel.title}.", status: :see_other
  rescue VideoPlatformApiClient::Error => error
    redirect_to channels_admin_path, alert: error.message, status: :see_other
  end

  def import_request
    log = ApiRequestLog.find(params[:id])
    unless log.endpoint == "channels.list" && log.http_status&.between?(200, 299)
      raise VideoPlatformApiClient::Error, "Only successful channel responses can be imported."
    end
    channel = VideoPlatformChannelSync.new(user: @user).from_channel_response(JSON.parse(log.response_body))
    redirect_to channels_admin_path(request: log.id), notice: "Imported and synced #{channel.title}.", status: :see_other
  rescue JSON::ParserError
    redirect_to channels_admin_path, alert: "The saved response is not valid JSON.", status: :see_other
  rescue VideoPlatformApiClient::Error => error
    redirect_to channels_admin_path(request: log&.id), alert: error.message, status: :see_other
  end

  private

  def require_local_preview
    address = IPAddr.new(request.get_header("REMOTE_ADDR").to_s)
    return if (Rails.env.development? || Rails.env.test?) &&
      address.loopback? && %w[localhost 127.0.0.1 ::1].include?(request.host)

    head :not_found
  rescue IPAddr::InvalidAddressError
    head :not_found
  end

  def load_preview_user
    @user = User.find_by(email: "preview@example.invalid")
    return if @user

    render plain: "Preview data is missing. Run bin/rails db:seed in development.", status: :service_unavailable
  end

  def require_admin
    head :not_found unless @user.admin?
  end
end
