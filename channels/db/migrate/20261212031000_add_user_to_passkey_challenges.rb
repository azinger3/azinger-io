class AddUserToPasskeyChallenges < ActiveRecord::Migration[8.1]
  def change
    add_reference :passkey_challenges, :user, foreign_key: true
  end
end
