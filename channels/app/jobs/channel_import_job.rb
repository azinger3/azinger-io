class ChannelImportJob < ApplicationJob
  def perform(import_id)
    import = ChannelImport.find(import_id)
    import.update!(status: "running")
    sync = VideoPlatformChannelSync.new(user: import.user)
    channel = case import.kind
    when "handle" then sync.by_handle(import.target)
    when "id" then sync.by_id(import.target)
    when "sync" then sync.by_channel(import.user.channels.find(import.target))
    when "request"
      log = ApiRequestLog.where(triggered_by_user: import.user).find(import.target)
      sync.from_channel_response(JSON.parse(log.response_body))
    end
    message = "Synced #{channel.title}."
    if sync.skipped_video_count.positive?
      message += " Skipped #{sync.skipped_video_count} #{'video'.pluralize(sync.skipped_video_count)} from other channels."
    end
    import.update!(status: "succeeded", result_message: message)
  rescue VideoPlatformApiClient::Error => error
    import.update!(status: "failed", result_message: error.message)
  rescue JSON::ParserError
    import.update!(status: "failed", result_message: "The saved response is not valid JSON.")
  rescue StandardError => error
    Rails.error.report(error, handled: false)
    import&.update!(status: "failed", result_message: "The import failed unexpectedly. Please try again.")
    raise
  end
end
