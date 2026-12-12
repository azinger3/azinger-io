require "ipaddr"

class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  private

  def require_local_preview
    address = IPAddr.new(request.get_header("REMOTE_ADDR").to_s)
    return if (Rails.env.development? || Rails.env.test?) &&
      address.loopback? && %w[localhost 127.0.0.1 ::1].include?(request.host)

    head :not_found
  rescue IPAddr::InvalidAddressError
    head :not_found
  end

  def require_login
    token = session[:login_token]
    @login_session = LoginSession.includes(:user).find_by(token_digest: LoginSession.digest(token)) if token.is_a?(String)
    @user = @login_session.user if @login_session && @login_session.expires_at.future?
    redirect_to channels_login_path unless @user
  end

  def require_admin
    head :not_found unless @user.admin?
  end
end
