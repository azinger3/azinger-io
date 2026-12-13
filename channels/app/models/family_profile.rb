class FamilyProfile < ApplicationRecord
  belongs_to :user
  validates :name, presence: true, length: { maximum: 40 }
  validates :avatar_color, inclusion: { in: 0..4 }
end
