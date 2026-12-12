class User < ApplicationRecord
  has_many :user_channels, dependent: :destroy
  has_many :channels, through: :user_channels
  has_many :credentials, dependent: :destroy
  has_many :login_sessions, dependent: :destroy
  belongs_to :whitelist_owner, class_name: "User", optional: true

  def library_owner
    whitelist_owner || self
  end
end
