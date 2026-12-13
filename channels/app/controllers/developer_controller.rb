class DeveloperController < ApplicationController
  class AlreadyRegistered < StandardError; end

  before_action :require_channels_access
  before_action :require_developer, except: %i[login create_session]
  before_action :prevent_caching

  def login
  end

  def create_session
    return login_error("Too many attempts. Try again in 15 minutes.", :too_many_requests) unless DeveloperRateLimit.allow_attempt?

    username = ENV["RJVCA_USER"].presence || PrivateConfig.read(Rails.configuration.x.keyvault_path, "RJVCA_USER")
    password = ENV["RJVCA_PASS"].presence || PrivateConfig.read(Rails.configuration.x.keyvault_path, "RJVCA_PASS")
    return login_error("Developer credentials are not configured.", :service_unavailable) if username.blank? || password.blank?
    if Rails.env.production? && password.length < 15
      return login_error("Developer password must contain at least 15 characters.", :service_unavailable)
    end

    valid_user = ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest(params[:username].to_s), Digest::SHA256.hexdigest(username))
    valid_password = ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest(params[:password].to_s), Digest::SHA256.hexdigest(password))
    return redirect_to(channels_developer_login_path, alert: "Invalid developer credentials.", status: :see_other) unless valid_user && valid_password

    LoginSession.where(token_digest: LoginSession.digest(session[:login_token])).delete_all if session[:login_token].is_a?(String)
    DeveloperSession.where(token_digest: DeveloperSession.digest(session[:developer_token])).delete_all if session[:developer_token].is_a?(String)
    reset_session
    token = SecureRandom.urlsafe_base64(32)
    DeveloperSession.create!(token_digest: DeveloperSession.digest(token), expires_at: 8.hours.from_now)
    session[:developer_token] = token
    redirect_to channels_developer_path, status: :see_other
  rescue PrivateConfig::Error => error
    login_error(error.message, :service_unavailable)
  end

  def index
    @requests = FamilyRequest.order(created_at: :desc)
    @families = User.where(admin: true).order(:display_name)
  end

  def invite
    request_record = FamilyRequest.find(params[:id])
    token = nil
    FamilyRequest.transaction do
      request_record.lock!
      user = request_record.invited_user
      raise AlreadyRegistered if user&.family_registered?
      user ||= User.create!(email: "pending-#{SecureRandom.hex(16)}@example.invalid", display_name: request_record.family_name, admin: true)
      InviteCode.available.where(invited_user: user).update_all(revoked_at: Time.current)
      token, @registration_code = InviteCode.issue_with_code!(user: user, created_by: nil)
      request_record.update!(status: "invited", invited_user: user)
      @family_request = request_record
    end
    @invite_link = "#{request.base_url}#{channels_register_path}##{token}"
  rescue AlreadyRegistered
    redirect_to channels_developer_path, alert: "This family is already registered.", status: :see_other
  end

  def family
    @family = User.where(admin: true).find(params[:id])
    SupportAccess.create!(user: @family, action: "read_only_view")
    @profiles = @family.family_profiles.order(:id)
    @subscriptions = @family.user_channels.includes(:channel).order(:position, :id)
    @videos = Video.where(channel_id: @subscriptions.select(&:active?).map(&:channel_id), embeddable: true).order(published_at: :desc).limit(30)
  end

  def destroy_session
    @developer_session.destroy!
    reset_session
    redirect_to channels_developer_login_path, status: :see_other
  end

  private

  def login_error(message, status)
    flash.now[:alert] = message
    render :login, status: status
  end

  def require_developer
    token = session[:developer_token]
    @developer_session = DeveloperSession.find_by(token_digest: DeveloperSession.digest(token)) if token.is_a?(String)
    redirect_to channels_developer_login_path unless @developer_session && @developer_session.expires_at.future?
  end

  def prevent_caching
    response.headers["Cache-Control"] = "no-store"
  end
end
