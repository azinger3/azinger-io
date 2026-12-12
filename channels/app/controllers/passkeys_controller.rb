class PasskeysController < ApplicationController
  before_action :require_local_preview
  before_action :require_passkey_host
  before_action :prevent_caching
  before_action :require_login, only: :logout

  def login
    @accounts = User.joins(:credentials).distinct.order(:display_name)
  end

  def register
  end

  def registration_options
    token = params[:invite_token]
    invite = InviteCode.available.includes(:invited_user).find_by(code: Digest::SHA256.hexdigest(token.to_s)) if token.is_a?(String)
    return render_error("This invitation is invalid or expired.") unless invite && !invite.invited_user.credentials.exists?

    user = invite.invited_user
    user.update!(webauthn_id: WebAuthn.generate_user_handle) if user.webauthn_id.blank?
    options = relying_party.options_for_registration(
      user: { id: user.webauthn_id, name: user.display_name, display_name: user.display_name },
      authenticator_selection: { resident_key: "required", user_verification: "required" }
    )
    store_challenge(options, "registration", invite)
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

      user.credentials.create!(external_id: result.id, public_key: result.public_key, sign_count: result.sign_count)
      @registered = true
    end
    return render_error("This invitation has already been used.") unless @registered

    establish_login(user)
    render json: { redirect: channels_path }
  rescue WebAuthn::Error, ActiveRecord::RecordNotUnique
    render_error("Passkey registration could not be verified.")
  end

  def login_options
    user = User.find_by(id: params[:user_id])
    return render_error("Select an account with a registered passkey.") unless user && user.credentials.exists?

    options = relying_party.options_for_authentication(allow: user.credentials.pluck(:external_id), user_verification: "required")
    store_challenge(options, "login", user: user)
    render json: options
  end

  def create_login
    challenge = consume_challenge("login")
    return render_error("Sign-in expired. Start again.") unless challenge

    raw = credential_params
    stored = Credential.find_by(external_id: raw["id"], user_id: challenge.user_id)
    return render_error("Passkey sign-in could not be verified.") unless stored

    handle = raw.dig("response", "userHandle")
    return render_error("Passkey sign-in could not be verified.") if handle.present? && handle != stored.user.webauthn_id

    stored.with_lock do
      result = relying_party.verify_authentication(raw, challenge.challenge, public_key: stored.public_key,
        sign_count: stored.sign_count, user_verification: true)
      stored.update!(sign_count: result.sign_count, last_used_at: Time.current)
    end
    establish_login(stored.user)
    render json: { redirect: channels_path }
  rescue WebAuthn::Error
    render_error("Passkey sign-in could not be verified.")
  end

  def logout
    @login_session.destroy!
    reset_session
    redirect_to channels_login_path, status: :see_other
  end

  private

  def require_passkey_host
    head :not_found unless request.host == "localhost" && request.protocol == "http://"
  end

  def prevent_caching
    response.headers["Cache-Control"] = "no-store"
  end

  def relying_party
    @relying_party ||= WebAuthn::RelyingParty.new(
      name: "Channels local preview", id: "localhost", allowed_origins: [ request.base_url ],
      verify_cross_origin: true, allowed_top_origins: []
    )
  end

  def store_challenge(options, purpose, invite = nil, user: nil)
    challenge = PasskeyChallenge.create!(challenge: options.challenge, purpose: purpose,
      invite_code: invite, user: user, expires_at: 5.minutes.from_now)
    session[:passkey_challenge_id] = challenge.id
  end

  def consume_challenge(purpose)
    PasskeyChallenge.consume(session.delete(:passkey_challenge_id), purpose)
  end

  def credential_params
    params.require(:credential).permit!.to_h
  end

  def establish_login(user)
    if session[:login_token].is_a?(String)
      LoginSession.where(token_digest: LoginSession.digest(session[:login_token])).delete_all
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
