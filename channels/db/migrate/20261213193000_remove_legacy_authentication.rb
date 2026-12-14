class RemoveLegacyAuthentication < ActiveRecord::Migration[8.1]
  def up
    unrecorded = select_value(<<~SQL).to_i
      SELECT COUNT(*)
      FROM users
      WHERE registered_at IS NULL
        AND (
          EXISTS (SELECT 1 FROM credentials WHERE credentials.user_id = users.id)
          OR EXISTS (SELECT 1 FROM invite_codes WHERE invite_codes.invited_user_id = users.id AND invite_codes.used_by_id = users.id)
        )
    SQL
    raise ActiveRecord::MigrationError, "Family registrations must be backfilled before removing legacy authentication data" if unrecorded.positive?

    drop_table :passkey_challenges
    drop_table :credentials
    remove_index :users, :webauthn_id
    remove_column :users, :webauthn_id
    remove_column :users, :recovery_code_digest
    remove_column :login_sessions, :pin_reset_authorized_until
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Restore a database backup to recover legacy authentication data"
  end
end
