class ChannelImportJob < ApplicationJob
  def perform(import_id)
    # find the import record
    import = ChannelImport.find(import_id)

    # mark the import as running before starting the sync
    import.update!(status: "running")

    # initialize the sync object for the user
    sync = VideoPlatformChannelSync.new(user: import.user)

    # determine the channel based on the import kind
    channel = case import.kind
    when "handle" then sync.by_handle(import.target)
    when "id" then sync.by_id(import.target)
    when "sync" then sync.by_channel(import.user.channels.find(import.target))
    when "request"
      log = ApiRequestLog.where(triggered_by_user: import.user).find(import.target)
      sync.from_channel_response(JSON.parse(log.response_body))
    end

    # prepare the result message for the import
    message = "Synced #{channel.title}."

    # append information about skipped videos if any
    if sync.skipped_video_count.positive?
      message += " Skipped #{sync.skipped_video_count} #{'video'.pluralize(sync.skipped_video_count)} from other channels."
    end

    # update the import record with the final status and message
    import.update!(status: "succeeded", result_message: message)
  rescue VideoPlatformApiClient::Error => error
    # update the import record with the failure status and error message
    import.update!(status: "failed", result_message: error.message)
  rescue JSON::ParserError
    # update the import record with the failure status and JSON parsing error message
    import.update!(status: "failed", result_message: "The saved response is not valid JSON.")
  rescue StandardError => error
    # report the unexpected error and update the import record with a generic failure message
    Rails.error.report(error, handled: false)
    import&.update!(status: "failed", result_message: "The import failed unexpectedly. Please try again.")
    raise
  end
end
