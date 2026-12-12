class Channel < ApplicationRecord
  has_many :user_channels, dependent: :destroy
  has_many :videos, dependent: :destroy
end
