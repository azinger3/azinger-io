class AddGuidedFamilySetup < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :username, :string
    add_column :users, :parent_pin_digest, :string
    add_column :users, :pin_failures, :integer, default: 0, null: false
    add_column :users, :pin_locked_until, :datetime
    add_index :users, :username, unique: true

    create_table :family_profiles do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :avatar_color, default: 0, null: false
      t.timestamps
    end
    add_reference :login_sessions, :family_profile, foreign_key: true
    add_column :login_sessions, :parent_unlocked_until, :datetime
    add_column :login_sessions, :pin_reset_authorized_until, :datetime
    add_column :passkey_challenges, :pending_username, :string

    create_table :family_requests do |t|
      t.string :family_name, null: false
      t.string :contact_email, null: false
      t.string :status, null: false, default: "pending"
      t.references :invited_user, foreign_key: { to_table: :users }
      t.timestamps
    end

    create_table :developer_sessions do |t|
      t.string :token_digest, null: false, index: { unique: true }
      t.datetime :expires_at, null: false
      t.timestamps
    end
    create_table :developer_rate_limits do |t|
      t.integer :attempts, default: 0, null: false
      t.datetime :window_started_at, null: false
    end
    create_table :support_accesses do |t|
      t.references :user, null: false, foreign_key: true
      t.string :action, null: false
      t.timestamps
    end

    users = select_all("SELECT id, email, display_name, admin, whitelist_owner_id FROM users ORDER BY id")
    used = {}
    users.each do |user|
      next unless user["admin"] == true || user["admin"] == 1

      base = user["email"].to_s.split("@").first.to_s.downcase.gsub(/[^a-z0-9_]/, "_")[0, 30]
      base = "family_#{user['id']}" if base.length < 3
      username = used[base] ? "family_#{user['id']}" : base
      suffix = 0
      while used[username]
        suffix += 1
        username = "#{base[0, 29 - suffix.to_s.length]}_#{suffix}"
      end
      used[username] = true
      execute "UPDATE users SET username = #{connection.quote(username)} WHERE id = #{user['id'].to_i}"
    end
    users.each do |user|
      next unless user["whitelist_owner_id"]

      execute "INSERT INTO family_profiles (user_id, name, avatar_color, created_at, updated_at) VALUES " \
        "(#{user['whitelist_owner_id'].to_i}, #{connection.quote(user['display_name'])}, 0, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)"
    end
  end

  def down
    drop_table :support_accesses
    drop_table :developer_rate_limits
    drop_table :developer_sessions
    drop_table :family_requests
    remove_column :passkey_challenges, :pending_username
    remove_column :login_sessions, :pin_reset_authorized_until
    remove_column :login_sessions, :parent_unlocked_until
    remove_reference :login_sessions, :family_profile, foreign_key: true
    drop_table :family_profiles
    remove_index :users, :username
    remove_column :users, :pin_locked_until
    remove_column :users, :pin_failures
    remove_column :users, :parent_pin_digest
    remove_column :users, :username
  end
end
