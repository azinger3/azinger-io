class FamilyRequestsController < ApplicationController
  before_action :require_channels_access
  before_action only: :create do
    limit_public_requests(name: "waitlist", per_ip: 10, total: 100, period: 1.hour)
  end

  def new
    @family_request = FamilyRequest.new
  end

  def create
    @family_request = FamilyRequest.new(params.require(:family_request).permit(:family_name, :contact_email))
    if @family_request.save
      redirect_to channels_login_path, notice: "Request received. Your invitation will be sent manually after review.", status: :see_other
    else
      render :new, status: :unprocessable_entity
    end
  end
end
