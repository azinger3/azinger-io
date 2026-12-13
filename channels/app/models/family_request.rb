class FamilyRequest < ApplicationRecord
  belongs_to :invited_user, class_name: "User", optional: true
  validates :family_name, presence: true, length: { maximum: 80 }
  validates :contact_email, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }
end
