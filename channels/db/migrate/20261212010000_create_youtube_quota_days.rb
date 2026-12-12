class CreateYoutubeQuotaDays < ActiveRecord::Migration[8.1]
  def change
    create_table :youtube_quota_days do |t|
      t.date :day, null: false, index: { unique: true }
      t.integer :units, null: false, default: 0
      t.integer :searches, null: false, default: 0
      t.timestamps
    end
  end
end
