class ApiRequestLog < ApplicationRecord
  belongs_to :triggered_by_user, class_name: "User", optional: true

  def self.prune!
    where.not(id: order(id: :desc).limit(200).select(:id)).delete_all
  end
end
