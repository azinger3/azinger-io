class InvitationsController < ApplicationController
  before_action :require_local_preview
  before_action :require_login
  before_action :require_admin

  def create
    return head :not_found unless request.host == "localhost" && request.protocol == "http://"

    user = User.where(admin: false, whitelist_owner: @user).find(params[:user_id])
    return redirect_to(channels_admin_path, alert: "This account already has a passkey.", status: :see_other) if user.credentials.exists?

    token = nil
    InviteCode.transaction do
      InviteCode.available.where(invited_user: user).update_all(revoked_at: Time.current)
      token = InviteCode.issue!(user: user, created_by: @user)
    end
    response.headers["Cache-Control"] = "no-store"
    @invitee = user
    @invite_link = "#{request.base_url}#{channels_register_path}##{token}"
  end
end
