require "ipaddr"

class WatcherController < ApplicationController
  before_action :require_local_preview
  before_action :load_preview_user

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

  def update_settings
    selected_ids = Array(params[:channel_ids]).map(&:to_s)
    @user.user_channels.find_each do |subscription|
      subscription.update!(active: selected_ids.include?(subscription.channel_id.to_s))
    end
    redirect_to channels_settings_path, notice: "Your channel choices were saved.", status: :see_other
  end

  def admin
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
end
