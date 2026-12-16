require "test_helper"
require Rails.root.join("db/migrate/20261215180000_rename_family_requests_to_waitlist_entries")

class WaitlistMigrationDatabase < ActiveRecord::Base
  self.abstract_class = true
end

class WaitlistMigrationTest < ActiveSupport::TestCase
  setup do
    WaitlistMigrationDatabase.establish_connection(adapter: "sqlite3", database: ":memory:")
    @db = WaitlistMigrationDatabase.lease_connection
    @db.create_table(:users) { |t| t.string :name }
    @db.create_table(:family_requests) do |t|
      t.string :family_name, null: false
      t.string :contact_email, null: false
      t.string :status, null: false, default: "pending"
      t.references :invited_user, foreign_key: { to_table: :users }
      t.timestamps
    end
    @db.execute("INSERT INTO users (id, name) VALUES (1, 'Family')")
    @db.execute("INSERT INTO family_requests (id, family_name, contact_email, status, invited_user_id, created_at, updated_at) VALUES (1, 'Family', 'family@example.invalid', 'invited', 1, '2026-01-01', '2026-01-02')")
  end

  teardown do
    WaitlistMigrationDatabase.connection_pool.disconnect!
  end

  test "rename preserves records, indexes, and foreign keys in both directions" do
    migration = RenameFamilyRequestsToWaitlistEntries.new
    migration.exec_migration(@db, :up)
    assert_not @db.data_source_exists?(:family_requests)
    entry = @db.select_one("SELECT * FROM waitlist_entries WHERE id = 1")
    assert_equal [ "Family", "family@example.invalid", "invited", 1 ],
      entry.values_at("family_name", "contact_email", "status", "invited_user_id")
    assert @db.index_exists?(:waitlist_entries, :invited_user_id)
    assert @db.foreign_key_exists?(:waitlist_entries, :users, column: :invited_user_id)

    migration.exec_migration(@db, :down)
    assert_not @db.data_source_exists?(:waitlist_entries)
    assert_equal "invited", @db.select_value("SELECT status FROM family_requests WHERE id = 1")
    assert @db.foreign_key_exists?(:family_requests, :users, column: :invited_user_id)
  end
end
