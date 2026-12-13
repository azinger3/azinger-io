class LoginSession < ApplicationRecord
  belongs_to :user
  belongs_to :family_profile, optional: true

  def self.digest(token)
    Digest::SHA256.hexdigest(token)
  end
end
