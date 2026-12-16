class WaitlistEntriesController < ApplicationController
  before_action :require_channels_access
  before_action only: :create do
    limit_public_requests(name: "waitlist", per_ip: 10, total: 100, period: 1.hour)
  end

  def new
    @waitlist_entry = WaitlistEntry.new
  end

  def create
    entry_params = params[:waitlist_entry] || params.require(:family_request)
    @waitlist_entry = WaitlistEntry.new(entry_params.permit(:family_name, :contact_email))
    if @waitlist_entry.save
      redirect_to channels_login_path,
        notice: "Request received. Your invitation will be sent manually after review.",
        status: :see_other
    else
      render :new, status: :unprocessable_entity
    end
  end
end
