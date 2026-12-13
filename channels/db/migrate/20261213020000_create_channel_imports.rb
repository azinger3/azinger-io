class CreateChannelImports < ActiveRecord::Migration[8.1]
  def change
    create_table :channel_imports do |t|
      t.references :user, null: false, foreign_key: true
      t.string :kind, null: false
      t.string :target, null: false
      t.string :status, null: false, default: "queued"
      t.string :job_id
      t.string :result_message
      t.timestamps
    end
    add_index :channel_imports, [ :user_id, :kind, :target ], unique: true,
      where: "status IN ('queued', 'running')", name: "index_active_channel_imports"
  end
end
