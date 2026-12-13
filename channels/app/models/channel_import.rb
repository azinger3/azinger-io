class ChannelImport < ApplicationRecord
  belongs_to :user

  validates :kind, inclusion: { in: %w[handle id sync request] }
  validates :target, presence: true
  validates :status, inclusion: { in: %w[queued running succeeded failed] }

  def active?
    status.in?(%w[queued running])
  end

  def refresh_queue_status!
    return unless active? && ActiveJob::Base.queue_adapter.is_a?(ActiveJob::QueueAdapters::SolidQueueAdapter)

    job = SolidQueue::Job.find_by(active_job_id: job_id) if job_id.present?
    interrupted = job&.failed_execution.present? || job&.finished_at.present? ||
      (job.nil? && created_at < 1.minute.ago)
    if interrupted
      self.class.where(id: id, status: %w[queued running]).update_all(
        status: "failed", result_message: "The import was interrupted. Please try again.", updated_at: Time.current
      )
      reload
    end
  end
end
