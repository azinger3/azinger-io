class User < ApplicationRecord
  has_many :user_channels, dependent: :destroy
  has_many :channels, through: :user_channels
end
