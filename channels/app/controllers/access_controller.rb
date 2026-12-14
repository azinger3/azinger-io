class AccessController < ApplicationController
  before_action :require_channels_access
  before_action :prevent_caching
  before_action :require_login, only: :logout
  before_action only: %i[create_session create_registration] do
    limit_public_requests(name: "family-preview", per_ip: 30, total: 300, period: 15.minutes)
  end

  def login
    token = session[:login_token]
    active = LoginSession.find_by(token_digest: LoginSession.digest(token)) if token.is_a?(String)
    redirect_to channels_profiles_path if active && active.expires_at.future? && active.user.admin?
  end

  def register
  end

  def create_session
    user = User.find_by(username: params[:username].to_s.strip.downcase, admin: true)
    return redirect_to(channels_login_path, alert: "No registered family found for that username.", status: :see_other) unless user&.family_registered?

    establish_login(user)
    redirect_to channels_profiles_path, status: :see_other
  end

  def create_registration
    token = params[:invite_token]
    code = params[:invite_code]
    using_token = token.is_a?(String) && token.present?
    unless using_token || InvitationRateLimit.allow_attempt?
      return registration_error("Too many code attempts. Try again in 15 minutes or use an invitation link.", :too_many_requests)
    end
    invite = find_available_invite(token, code)
    return registration_error("This invitation is invalid or expired.") unless invite&.invited_user&.admin?

    user = invite.invited_user
    username = params[:username].to_s.strip.downcase
    return registration_error("Choose a username of 3–30 letters, numbers, or underscores.") unless username.match?(/\A[a-z0-9_]{3,30}\z/)

    registered = false
    User.transaction do
      user.lock!
      if !user.family_registered? && (user.username.blank? || user.username == username)
        scope = InviteCode.available.where(id: invite.id)
        scope = scope.where("registration_code_expires_at > ?", Time.current) unless using_token
        if scope.update_all(used_by_id: user.id, updated_at: Time.current) == 1
          user.update!(username: username, registered_at: Time.current)
          registered = true
        end
      end
    end
    return registration_error("This invitation is invalid, expired, or already used.") unless registered

    establish_login(user)
    redirect_to channels_profiles_path, status: :see_other
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    registration_error("This username is unavailable.")
  end

  def logout
    @login_session.destroy!
    reset_session
    redirect_to channels_login_path, status: :see_other
  end

  private

  def find_available_invite(token, code)
    if token.is_a?(String) && token.present?
      InviteCode.available.includes(:invited_user).find_by(code: Digest::SHA256.hexdigest(token))
    elsif code.is_a?(String) && code.match?(/\A[0-9]{4}\z/)
      InviteCode.available.includes(:invited_user).where("registration_code_expires_at > ?", Time.current)
        .find_by(registration_code_digest: InviteCode.code_digest(code))
    end
  end

  def registration_error(message, status = :unprocessable_entity)
    flash.now[:alert] = message
    render :register, status: status
  end

  def prevent_caching
    response.headers["Cache-Control"] = "no-store"
  end

  def establish_login(user)
    if session[:login_token].is_a?(String)
      LoginSession.where(token_digest: LoginSession.digest(session[:login_token])).delete_all
    end
    if session[:developer_token].is_a?(String)
      DeveloperSession.where(token_digest: DeveloperSession.digest(session[:developer_token])).delete_all
    end
    reset_session
    token = SecureRandom.urlsafe_base64(32)
    user.login_sessions.create!(token_digest: LoginSession.digest(token), expires_at: 30.days.from_now)
    session[:login_token] = token
  end
end
