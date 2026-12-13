class ProfilesController < ApplicationController
  before_action :require_channels_access
  before_action :require_login
  before_action :require_admin, only: %i[create destroy]
  before_action :require_parent_selection, only: %i[pin_setup set_pin]
  before_action :prevent_caching

  def index
    @login_session.update!(family_profile: nil, parent_unlocked_until: nil, pin_reset_authorized_until: nil)
    @profiles = @user.family_profiles.order(:id)
  end

  def select
    profile = @user.family_profiles.find(params[:id])
    @login_session.update!(family_profile: profile, parent_unlocked_until: nil, pin_reset_authorized_until: nil)
    redirect_to channels_watch_path, status: :see_other
  end

  def parent
    @login_session.update!(family_profile: nil, parent_unlocked_until: nil, pin_reset_authorized_until: nil)
    redirect_to channels_pin_setup_path if @user.parent_pin_digest.blank?
  end

  def unlock
    return redirect_to channels_parent_path, status: :see_other if @user.parent_pin_digest.blank?

    if @user.verify_parent_pin(params[:parent_pin])
      @login_session.update!(family_profile: nil, parent_unlocked_until: 15.minutes.from_now, pin_reset_authorized_until: nil)
      redirect_to channels_watch_path, status: :see_other
    else
      redirect_to channels_parent_path, alert: "Incorrect PIN or too many attempts. Try again later.", status: :see_other
    end
  end

  def pin_setup
    return if @user.parent_pin_digest.blank?

    head :not_found
  end

  def set_pin
    return head :not_found if @user.parent_pin_digest.present?
    pin = params[:parent_pin]
    unless pin.is_a?(String) && pin.match?(/\A[0-9]{4}\z/) && pin == params[:parent_pin_confirmation]
      return redirect_to channels_pin_setup_path, alert: "Enter the same four-digit PIN twice.", status: :see_other
    end

    saved = false
    @user.with_lock do
      if @user.parent_pin_digest.blank?
        @user.set_parent_pin!(pin)
        @user.login_sessions.update_all(parent_unlocked_until: nil, pin_reset_authorized_until: nil)
        saved = true
      end
    end
    return head :not_found unless saved

    @login_session.update!(family_profile: nil, parent_unlocked_until: 15.minutes.from_now, pin_reset_authorized_until: nil)
    redirect_to channels_settings_path, notice: "Parent PIN saved. Add profiles and choose your channels.", status: :see_other
  end

  def create
    profile = @user.family_profiles.new(params.require(:family_profile).permit(:name, :avatar_color))
    if profile.save
      redirect_to channels_settings_path, notice: "Watcher profile added.", status: :see_other
    else
      redirect_to channels_settings_path, alert: profile.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def destroy
    profile = @user.family_profiles.find(params[:id])
    LoginSession.where(family_profile: profile).update_all(family_profile_id: nil)
    profile.destroy!
    redirect_to channels_settings_path, notice: "Watcher profile removed.", status: :see_other
  end

  private

  def prevent_caching
    response.headers["Cache-Control"] = "no-store"
  end
end
