class DeveloperSession < ApplicationRecord
  def self.digest(token)
    Digest::SHA256.hexdigest(token)
  end
end
