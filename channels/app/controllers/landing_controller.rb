class LandingController < ApplicationController
  before_action :require_channels_access

  def index
    token = session[:login_token]
    active = LoginSession.find_by(token_digest: LoginSession.digest(token)) if token.is_a?(String)
    redirect_to channels_profiles_path if active && active.expires_at.future? && active.user.admin?
  end
end
