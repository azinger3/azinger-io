class RenameFamilyRequestsToWaitlistEntries < ActiveRecord::Migration[8.1]
  def change
    rename_table :family_requests, :waitlist_entries
  end
end
