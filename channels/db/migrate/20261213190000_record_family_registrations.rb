class RecordFamilyRegistrations < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :registered_at, :datetime
    backfill_registrations
  end

  def backfill_registrations
    execute <<~SQL
      UPDATE users
      SET registered_at = COALESCE(
        (SELECT MIN(created_at) FROM credentials WHERE credentials.user_id = users.id),
        (SELECT MIN(updated_at) FROM invite_codes WHERE invite_codes.invited_user_id = users.id AND invite_codes.used_by_id = users.id)
      )
      WHERE EXISTS (SELECT 1 FROM credentials WHERE credentials.user_id = users.id)
         OR EXISTS (SELECT 1 FROM invite_codes WHERE invite_codes.invited_user_id = users.id AND invite_codes.used_by_id = users.id)
    SQL
  end

  def down
    remove_column :users, :registered_at
  end
end
