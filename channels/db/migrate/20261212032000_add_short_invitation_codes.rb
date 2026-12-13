class AddShortInvitationCodes < ActiveRecord::Migration[8.1]
  def change
    add_column :invite_codes, :registration_code_digest, :string
    add_column :invite_codes, :registration_code_expires_at, :datetime
    add_index :invite_codes, :registration_code_digest, unique: true

    create_table :invitation_rate_limits do |t|
      t.integer :attempts, default: 0, null: false
      t.datetime :window_started_at, null: false
    end
  end
end
