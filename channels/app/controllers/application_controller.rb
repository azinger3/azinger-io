require "ipaddr"

class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes
  helper_method :parent_mode?, :family_security_enabled?
  after_action :expire_legacy_session_cookie

  private

  def expire_legacy_session_cookie
    cookies.delete(:_channels_session, path: "/", secure: Rails.env.production?) if cookies.key?("_channels_session")
  end

  def require_channels_access
    return if Rails.env.production? && request.base_url == "https://azinger.io"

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
    @user = @login_session.user if @login_session && @login_session.expires_at.future? && @login_session.user.admin?
    redirect_to channels_login_path unless @user
  end

  def limit_public_requests(name:, per_ip:, total:, period:)
    return unless Rails.env.production?

    client = OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, request.remote_ip)
    { "all" => total, client => per_ip }.each do |key, limit|
      count = Rails.cache.increment("channels:#{name}:#{key}", 1, expires_in: period)
      if count.nil?
        Rails.logger.error("Channels #{name} rate limiter is unavailable")
        return render plain: "Please try again later.", status: :service_unavailable
      end
      next if count <= limit

      return render json: { error: "Too many attempts. Please try again later." }, status: :too_many_requests if request.format.json?
      return render plain: "Too many attempts. Please try again later.", status: :too_many_requests
    end
  end

  def require_admin
    head :not_found unless parent_mode?
  end

  def family_security_enabled?
    Rails.configuration.x.family_security_enabled == true
  end

  def parent_mode?
    @user&.admin? && @login_session&.family_profile_id.nil? &&
      (!family_security_enabled? || @login_session.parent_unlocked_until&.future?)
  end

  def require_profile
    return redirect_to(channels_pin_setup_path) if family_security_enabled? && @user.parent_pin_digest.blank?
    return if parent_mode? || @user.family_profiles.exists?(id: @login_session.family_profile_id)

    redirect_to channels_profiles_path
  end
end
