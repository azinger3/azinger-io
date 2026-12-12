class PreviewPwaController < ApplicationController
  skip_after_action :verify_same_origin_request, only: :service_worker

  def manifest
    render "pwa/manifest", formats: :json
  end

  def service_worker
    response.headers["Service-Worker-Allowed"] = "/channels"
    render "pwa/service-worker", formats: :js
  end
end
