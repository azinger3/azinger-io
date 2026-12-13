class InviteCode < ApplicationRecord
  belongs_to :invited_user, class_name: "User"
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :used_by, class_name: "User", optional: true

  def self.issue!(user:, created_by:)
    token = SecureRandom.urlsafe_base64(32)
    create!(code: Digest::SHA256.hexdigest(token), invited_user: user, created_by: created_by, expires_at: 24.hours.from_now)
    token
  end

  def self.issue_with_code!(user:, created_by:)
    transaction do
      token = issue!(user: user, created_by: created_by)
      invite = find_by!(code: Digest::SHA256.hexdigest(token))
      where("registration_code_expires_at <= ? OR revoked_at IS NOT NULL OR used_by_id IS NOT NULL", Time.current)
        .update_all(registration_code_digest: nil, registration_code_expires_at: nil)

      registration_code = nil
      10.times do
        code = format("%04d", SecureRandom.random_number(10_000))
        begin
          transaction(requires_new: true) do
            invite.update!(registration_code_digest: code_digest(code), registration_code_expires_at: 10.minutes.from_now)
          end
          registration_code = code
          break
        rescue ActiveRecord::RecordNotUnique
          next
        end
      end
      raise ActiveRecord::RecordNotUnique, "Could not generate a unique registration code" unless registration_code

      [ token, registration_code ]
    end
  end

  def self.code_digest(code)
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "channels-invitation:#{code}")
  end

  def self.available
    where(used_by_id: nil, revoked_at: nil).where("expires_at > ?", Time.current)
  end
end
