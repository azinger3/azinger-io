class AddLocalPasskeyAccess < ActiveRecord::Migration[8.1]
  def change
    add_reference :users, :whitelist_owner, foreign_key: { to_table: :users }
    add_reference :invite_codes, :invited_user, foreign_key: { to_table: :users }

    create_table :passkey_challenges do |t|
      t.string :challenge, null: false
      t.string :purpose, null: false
      t.references :invite_code, foreign_key: true
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.timestamps
    end

    create_table :login_sessions do |t|
      t.references :user, null: false, foreign_key: true
      t.string :token_digest, null: false, index: { unique: true }
      t.datetime :expires_at, null: false
      t.timestamps
    end
  end
end
