require "test_helper"
require Rails.root.join("db/migrate/20261213190000_record_family_registrations")
require Rails.root.join("db/migrate/20261213193000_remove_legacy_authentication")

class LegacyMigrationDatabase < ActiveRecord::Base
  self.abstract_class = true
end

class LegacyAuthenticationMigrationTest < ActiveSupport::TestCase
  setup do
    LegacyMigrationDatabase.establish_connection(adapter: "sqlite3", database: ":memory:")
    @db = LegacyMigrationDatabase.lease_connection
    @db.create_table(:users) do |t|
      t.string :username
      t.string :parent_pin_digest
      t.string :webauthn_id, index: { unique: true }
      t.string :recovery_code_digest
    end
    @db.create_table(:credentials) do |t|
      t.references :user, null: false, foreign_key: true
      t.datetime :created_at, null: false
    end
    @db.create_table(:invite_codes) do |t|
      t.references :invited_user, foreign_key: { to_table: :users }
      t.references :used_by, foreign_key: { to_table: :users }
      t.datetime :updated_at, null: false
    end
    @db.create_table(:passkey_challenges) { |t| t.references :user, foreign_key: true }
    @db.create_table(:login_sessions) { |t| t.datetime :pin_reset_authorized_until }
    @db.execute("INSERT INTO users (id, username, parent_pin_digest) VALUES (1, 'legacy', 'preserved'), (2, 'invited', NULL), (3, 'pending', NULL)")
    @db.execute("INSERT INTO credentials (user_id, created_at) VALUES (1, '2026-01-01 00:00:00')")
    @db.execute("INSERT INTO invite_codes (invited_user_id, used_by_id, updated_at) VALUES (2, 2, '2026-02-01 00:00:00'), (3, NULL, '2026-02-01 00:00:00')")
  end

  teardown do
    LegacyMigrationDatabase.connection_pool.disconnect!
  end

  test "backfill and cleanup preserve registrations, PINs, and invitations" do
    RecordFamilyRegistrations.new.exec_migration(@db, :up)
    RemoveLegacyAuthentication.new.exec_migration(@db, :up)

    users = @db.select_all("SELECT username, parent_pin_digest, registered_at FROM users ORDER BY id").to_a
    assert users[0]["registered_at"].present?
    assert_equal "preserved", users[0]["parent_pin_digest"]
    assert users[1]["registered_at"].present?
    assert_nil users[2]["registered_at"]
    assert_equal 2, @db.select_value("SELECT COUNT(*) FROM invite_codes")
    assert_not @db.data_source_exists?(:credentials)
    assert_not @db.data_source_exists?(:passkey_challenges)
    assert_not @db.column_exists?(:users, :webauthn_id)
    assert_not @db.column_exists?(:users, :recovery_code_digest)
    assert_not @db.column_exists?(:login_sessions, :pin_reset_authorized_until)
  end

  test "cleanup refuses to remove records for an unrecorded registration" do
    RecordFamilyRegistrations.new.exec_migration(@db, :up)
    @db.execute("UPDATE users SET registered_at = NULL WHERE id = 1")

    assert_raises(ActiveRecord::MigrationError) { RemoveLegacyAuthentication.new.exec_migration(@db, :up) }
    assert @db.data_source_exists?(:credentials)
    assert @db.data_source_exists?(:passkey_challenges)
    assert_equal 1, @db.select_value("SELECT COUNT(*) FROM credentials")
  end

  test "cleanup cannot be rolled back without a backup" do
    assert_raises(ActiveRecord::IrreversibleMigration) { RemoveLegacyAuthentication.new.exec_migration(@db, :down) }
  end
end
