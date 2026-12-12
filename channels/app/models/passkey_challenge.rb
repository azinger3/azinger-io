class PasskeyChallenge < ApplicationRecord
  belongs_to :invite_code, optional: true
  belongs_to :user, optional: true

  def self.consume(id, purpose)
    challenge = find_by(id: id, purpose: purpose)
    return unless challenge
    return unless where(id: challenge.id, consumed_at: nil).where("expires_at > ?", Time.current).update_all(consumed_at: Time.current) == 1

    challenge
  end
end
