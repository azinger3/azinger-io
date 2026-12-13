class InvitationRateLimit < ApplicationRecord
  def self.allow_attempt?
    now = Time.current
    insert_all([ { id: 1, attempts: 0, window_started_at: Time.at(0) } ])
    where(id: 1).where("window_started_at <= ?", now - 15.minutes)
      .update_all(attempts: 0, window_started_at: now)
    return true if where(id: 1).where("attempts < ?", 5).update_all("attempts = attempts + 1") == 1

    find(1)
    false
  end
end
