class InviteCode < ApplicationRecord
  belongs_to :invited_user, class_name: "User"
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :used_by, class_name: "User", optional: true

  def self.issue!(user:, created_by:)
    token = SecureRandom.urlsafe_base64(32)
    create!(code: Digest::SHA256.hexdigest(token), invited_user: user, created_by: created_by, expires_at: 24.hours.from_now)
    token
  end

  def self.available
    where(used_by_id: nil, revoked_at: nil).where("expires_at > ?", Time.current)
  end
end
