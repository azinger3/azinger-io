class PasskeysController < ApplicationController
  before_action :require_channels_access
  before_action :require_passkey_host, unless: -> { !family_security_enabled? && %w[login register preview_login preview_register logout].include?(action_name) }
  before_action :prevent_caching
  before_action :require_preview_mode, only: %i[preview_login preview_register]
  before_action :require_login, only: %i[logout reset_pin reset_options reset_verify]
  before_action only: %i[registration_options login_options] do
    limit_public_requests(name: "passkey-options", per_ip: 30, total: 300, period: 15.minutes)
  end
  before_action only: %i[preview_login preview_register] do
    limit_public_requests(name: "family-preview", per_ip: 30, total: 300, period: 15.minutes)
  end

  def login
    token = session[:login_token]
    active = LoginSession.find_by(token_digest: LoginSession.digest(token)) if token.is_a?(String)
    redirect_to channels_profiles_path if active && active.expires_at.future? && active.user.admin?
  end

  def register
  end

  def preview_login
    user = User.find_by(username: params[:username].to_s.strip.downcase, admin: true)
    return redirect_to(channels_login_path, alert: "No registered family found for that username.", status: :see_other) unless user&.family_registered?

    establish_login(user)
    redirect_to channels_profiles_path, status: :see_other
  end

  def preview_register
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
          user.update!(username: username)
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

  def registration_options
    token = params[:invite_token]
    code = params[:invite_code]
    using_token = token.is_a?(String) && token.present?
    unless using_token
      return render json: { error: "Too many code attempts. Try again in 15 minutes or use an invitation link." }, status: :too_many_requests unless InvitationRateLimit.allow_attempt?
    end
    invite = find_available_invite(token, code)
    return render_error("This invitation is invalid or expired.") unless invite && invite.invited_user.admin? && !invite.invited_user.credentials.exists?

    user = invite.invited_user
    username = params[:username].to_s.strip.downcase.presence || user.username
    return render_error("Choose a username of 3–30 letters, numbers, or underscores.") unless username&.match?(/\A[a-z0-9_]{3,30}\z/)
    return render_error("This username is unavailable.") if (user.username.present? && user.username != username) || User.where(username: username).where.not(id: user.id).exists?
    user.with_lock do
      user.update!(webauthn_id: WebAuthn.generate_user_handle) if user.webauthn_id.blank?
    end
    options = relying_party.options_for_registration(
      user: { id: user.webauthn_id, name: username, display_name: user.display_name },
      authenticator_selection: { resident_key: "required", user_verification: "required" }
    )
    deadline = using_token ? 5.minutes.from_now : [ 5.minutes.from_now, invite.registration_code_expires_at ].min
    store_challenge(options, "registration", invite, expires_at: deadline, pending_username: username)
    render json: options
  end

  def create_registration
    challenge = consume_challenge("registration")
    return render_error("Registration expired. Start again.") unless challenge

    invite = challenge.invite_code
    return render_error("This invitation is invalid or expired.") unless invite && InviteCode.available.exists?(id: invite.id)

    result = relying_party.verify_registration(credential_params, challenge.challenge, user_verification: true)
    user = invite.invited_user
    ActiveRecord::Base.transaction do
      redeemed = InviteCode.available.where(id: invite.id).update_all(used_by_id: user.id, updated_at: Time.current)
      raise ActiveRecord::Rollback unless redeemed == 1 && !user.credentials.exists?

      user.update!(username: challenge.pending_username) if user.username.blank?
      user.credentials.create!(external_id: result.id, public_key: result.public_key, sign_count: result.sign_count)
      @registered = true
    end
    return render_error("This invitation has already been used.") unless @registered

    establish_login(user)
    render json: { redirect: user.parent_pin_digest.present? ? channels_profiles_path : channels_pin_setup_path }
  rescue WebAuthn::Error, ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    render_error("Passkey registration could not be verified.")
  end

  def login_options
    user = User.find_by(username: params[:username].to_s.strip.downcase, admin: true)
    return render_error("No passkey found for that username.") unless user && user.credentials.exists?

    options = relying_party.options_for_authentication(allow: user.credentials.pluck(:external_id), user_verification: "required")
    store_challenge(options, "login", user: user)
    render json: options
  end

  def create_login
    challenge = consume_challenge("login")
    return render_error("Sign-in expired. Start again.") unless challenge

    stored = verify_assertion(challenge)
    return render_error("Passkey sign-in could not be verified.") unless stored && stored.user.admin?
    establish_login(stored.user)
    render json: { redirect: channels_profiles_path }
  rescue WebAuthn::Error
    render_error("Passkey sign-in could not be verified.")
  end

  def reset_pin
  end

  def reset_options
    options = relying_party.options_for_authentication(allow: @user.credentials.pluck(:external_id), user_verification: "required")
    store_challenge(options, "reset_pin", user: @user)
    render json: options
  end

  def reset_verify
    challenge = consume_challenge("reset_pin")
    return render_error("Passkey verification expired. Start again.") unless challenge && challenge.user_id == @user.id
    return render_error("Passkey verification failed.") unless verify_assertion(challenge)

    @login_session.update!(pin_reset_authorized_until: 5.minutes.from_now, family_profile: nil, parent_unlocked_until: nil)
    render json: { redirect: channels_pin_setup_path }
  rescue WebAuthn::Error
    render_error("Passkey verification failed.")
  end

  def logout
    @login_session.destroy!
    reset_session
    redirect_to channels_login_path, status: :see_other
  end

  private

  def require_preview_mode
    head :not_found if family_security_enabled?
  end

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

  def require_passkey_host
    expected = Rails.env.production? ? "https://azinger.io" : "http://localhost"
    valid = Rails.env.production? ? request.base_url == expected : request.host == "localhost" && request.protocol == "http://"
    head :not_found unless valid
  end

  def prevent_caching
    response.headers["Cache-Control"] = "no-store"
  end

  def relying_party
    @relying_party ||= WebAuthn::RelyingParty.new(
      name: "Channels", id: Rails.env.production? ? "azinger.io" : "localhost",
      allowed_origins: [ Rails.env.production? ? "https://azinger.io" : request.base_url ],
      verify_cross_origin: true, allowed_top_origins: []
    )
  end

  def store_challenge(options, purpose, invite = nil, user: nil, expires_at: 5.minutes.from_now, pending_username: nil)
    challenge = PasskeyChallenge.create!(challenge: options.challenge, purpose: purpose,
      invite_code: invite, user: user, expires_at: expires_at, pending_username: pending_username)
    session[:passkey_challenge_id] = challenge.id
  end

  def consume_challenge(purpose)
    PasskeyChallenge.consume(session.delete(:passkey_challenge_id), purpose)
  end

  def credential_params
    params.require(:credential).permit!.to_h
  end

  def verify_assertion(challenge)
    raw = credential_params
    stored = Credential.find_by(external_id: raw["id"], user_id: challenge.user_id)
    return unless stored
    handle = raw.dig("response", "userHandle")
    return if handle.present? && handle != stored.user.webauthn_id

    stored.with_lock do
      result = relying_party.verify_authentication(raw, challenge.challenge, public_key: stored.public_key,
        sign_count: stored.sign_count, user_verification: true)
      stored.update!(sign_count: result.sign_count, last_used_at: Time.current)
    end
    stored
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

  def render_error(message)
    render json: { error: message }, status: :unprocessable_entity
  end
end
