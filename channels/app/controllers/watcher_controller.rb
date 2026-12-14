class WatcherController < ApplicationController
  SUGGESTED_CHANNELS = { "@braves" => "Braves", "@BenAzelart" => "Ben Azelart", "@dudeperfect" => "Dude Perfect" }.freeze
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

  before_action :require_channels_access
  before_action :require_login
  before_action :require_profile
  before_action :require_admin, only: %i[settings add_channel add_suggestion search_channels import_search_channel import_status update_settings admin video_platform_request import_request sync_channel]
  before_action { response.headers["Cache-Control"] = "no-store" }

  def index
    begin
      @video_platform_player_base_url = VideoPlatformApiClient.configured_player_base_url
    rescue VideoPlatformApiClient::Error => error
      @player_configuration_error = error.message
    end
    @channels = @user.library_owner.user_channels.where(active: true).order(:position, :id).includes(:channel).map(&:channel)
    @selected_channel = @channels.find { |channel| channel.id.to_s == params[:channel] }
    scope = Video.includes(:channel).where(channel_id: @selected_channel ? [ @selected_channel.id ] : @channels.map(&:id), embeddable: true)
    @shorts = scope.where(is_short: true).order(published_at: :desc)
    @episodes = scope.where(is_short: false).order(published_at: :desc)
  end

  def settings
    @subscriptions = @user.user_channels.includes(:channel).order(:position, :id)
    @profiles = @user.family_profiles.order(:id)
    @suggestions = suggested_channels.index_by { |channel| channel.handle.downcase }
    @imports = @user.channel_imports.order(created_at: :desc, id: :desc).limit(5)
  end

  def add_channel
    enqueue_import("handle", params[:handle].to_s.strip, channels_settings_path)
  end

  def add_suggestion
    channel = suggested_channels.find(params[:id])
    subscription = @user.user_channels.find_or_initialize_by(channel: channel)
    subscription.position = @user.user_channels.maximum(:position).to_i + 1 if subscription.new_record?
    subscription.update!(active: true)
    redirect_to channels_settings_path, notice: "Added #{channel.title}.", status: :see_other
  end

  def search_channels
    @query = params[:q].to_s.strip
    raise VideoPlatformApiClient::Error, "Enter a search term of 1–100 characters." unless @query.length.between?(1, 100)

    response = VideoPlatformApiClient.new(user: @user).call("search.list",
      { part: "snippet", type: "channel", q: @query, maxResults: "10" })
    items = response["items"]
    raise VideoPlatformApiClient::Error, "The video platform returned invalid search results." unless items.is_a?(Array)
    @results = items.map do |item|
      unless item.is_a?(Hash) && item["id"].is_a?(Hash) && item["snippet"].is_a?(Hash)
        raise VideoPlatformApiClient::Error, "The video platform returned invalid search results."
      end
      id = item["id"]["channelId"]
      title = item["snippet"]["title"]
      unless id.is_a?(String) && id.match?(/\AUC[A-Za-z0-9_-]{22}\z/) && title.is_a?(String) && title.present?
        raise VideoPlatformApiClient::Error, "The video platform returned invalid search results."
      end
      { id: id, title: title }
    end
  rescue VideoPlatformApiClient::Error => error
    redirect_to channels_settings_path, alert: error.message, status: :see_other
  end

  def import_search_channel
    enqueue_import("id", params[:channel_id].to_s, channels_settings_path)
  end

  def import_status
    @import = @user.channel_imports.find(params[:id])
    @import.refresh_queue_status!
    respond_to do |format|
      format.html
      format.json { render json: { status: @import.status, result_message: @import.result_message } }
    end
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
    @logs = ApiRequestLog.where(triggered_by_user: @user).order(id: :desc)
    @logs = @logs.where(endpoint: params[:endpoint]) if VideoPlatformApiClient::ENDPOINTS.key?(params[:endpoint])
    @logs = @logs.limit(200)
    @selected_log = @logs.find_by(id: params[:request]) if params[:request].present?
    @replay = @logs.find_by(id: params[:replay]) if params[:replay].present?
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
    enqueue_import("sync", channel.id.to_s, channels_admin_path)
  end

  def import_request
    log = ApiRequestLog.where(triggered_by_user: @user).find(params[:id])
    unless log.endpoint == "channels.list" && log.http_status&.between?(200, 299)
      raise VideoPlatformApiClient::Error, "Only successful channel responses can be imported."
    end
    enqueue_import("request", log.id.to_s, channels_admin_path)
  rescue VideoPlatformApiClient::Error => error
    redirect_to channels_admin_path(request: log&.id), alert: error.message, status: :see_other
  end

  private

  def suggested_channels
    Channel.where("LOWER(handle) IN (?)", SUGGESTED_CHANNELS.keys.map(&:downcase))
  end

  def enqueue_import(kind, target, fallback)
    existing = @user.channel_imports.find_by(kind: kind, target: target, status: %w[queued running])
    existing&.refresh_queue_status!
    begin
      import = @user.channel_imports.create!(kind: kind, target: target)
    rescue ActiveRecord::RecordNotUnique
      import = @user.channel_imports.where(kind: kind, target: target).order(id: :desc).first!
      return redirect_to channels_import_status_path(import), status: :see_other
    end
    begin
      job = ChannelImportJob.new(import.id)
      import.update!(job_id: job.job_id)
      raise ActiveJob::EnqueueError, "Job was not enqueued" unless job.enqueue
    rescue ActiveJob::EnqueueError, ActiveRecord::ActiveRecordError, SolidQueue::Job::EnqueueError => error
      Rails.error.report(error, handled: true)
      import.update!(status: "failed", result_message: "Could not start the import. Please try again.")
      return redirect_to fallback, alert: import.result_message, status: :see_other
    end
    redirect_to channels_import_status_path(import), status: :see_other
  rescue ActiveRecord::RecordInvalid
    redirect_to fallback, alert: "Enter a channel to import.", status: :see_other
  end
end
