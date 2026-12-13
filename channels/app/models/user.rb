class User < ApplicationRecord
  has_many :user_channels, dependent: :destroy
  has_many :channels, through: :user_channels
  has_many :credentials, dependent: :destroy
  has_many :login_sessions, dependent: :destroy
  has_many :family_profiles, dependent: :destroy
  has_many :channel_imports, dependent: :destroy
  belongs_to :whitelist_owner, class_name: "User", optional: true
  validates :username, uniqueness: true, format: { with: /\A[a-z0-9_]{3,30}\z/ }, allow_nil: true

  def library_owner
    whitelist_owner || self
  end

  def family_registered?
    credentials.exists? || InviteCode.where(invited_user_id: id, used_by_id: id).exists?
  end

  def set_parent_pin!(pin)
    update!(parent_pin_digest: BCrypt::Password.create(pin_secret(pin)), pin_failures: 0, pin_locked_until: nil)
  end

  def verify_parent_pin(pin)
    with_lock do
      return false if pin_locked_until&.future?
      update!(pin_failures: 0, pin_locked_until: nil) if pin_locked_until.present?
      if pin.is_a?(String) && pin.match?(/\A[0-9]{4}\z/) && BCrypt::Password.new(parent_pin_digest).is_password?(pin_secret(pin))
        update!(pin_failures: 0)
        true
      else
        failures = pin_failures + 1
        update!(pin_failures: failures, pin_locked_until: (15.minutes.from_now if failures >= 5))
        false
      end
    end
  end

  private

  def pin_secret(pin)
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "channels-parent-pin:#{pin}")
  end
end
