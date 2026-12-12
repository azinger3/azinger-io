class CreateChannelsFoundation < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :email, null: false, index: { unique: true }
      t.string :display_name, null: false
      t.string :webauthn_id, index: { unique: true }
      t.string :recovery_code_digest
      t.boolean :admin, null: false, default: false
      t.timestamps
    end

    create_table :credentials do |t|
      t.references :user, null: false, foreign_key: true
      t.string :external_id, null: false, index: { unique: true }
      t.text :public_key, null: false
      t.string :nickname
      t.integer :sign_count, null: false, default: 0
      t.datetime :last_used_at
      t.timestamps
    end

    create_table :invite_codes do |t|
      t.string :code, null: false, index: { unique: true }
      t.references :created_by, foreign_key: { to_table: :users }
      t.references :used_by, foreign_key: { to_table: :users }
      t.datetime :expires_at
      t.datetime :revoked_at
      t.timestamps
    end

    create_table :channels do |t|
      t.string :youtube_channel_id, null: false, index: { unique: true }
      t.string :uploads_playlist_id
      t.string :title, null: false
      t.string :handle
      t.string :avatar_url
      t.datetime :last_synced_at
      t.timestamps
    end

    create_table :user_channels do |t|
      t.references :user, null: false, foreign_key: true
      t.references :channel, null: false, foreign_key: true
      t.integer :position, null: false, default: 0
      t.boolean :active, null: false, default: true
      t.timestamps
      t.index [ :user_id, :channel_id ], unique: true
    end

    create_table :videos do |t|
      t.references :channel, null: false, foreign_key: true
      t.string :youtube_video_id, index: { unique: true }
      t.string :title, null: false
      t.string :thumbnail_url
      t.integer :duration_seconds
      t.boolean :is_short, null: false, default: false, index: true
      t.boolean :embeddable, null: false, default: true
      t.datetime :published_at
      t.timestamps
    end

    create_table :api_request_logs do |t|
      t.references :triggered_by_user, foreign_key: { to_table: :users }
      t.string :endpoint, null: false
      t.text :request_url
      t.json :query_params
      t.integer :http_status
      t.integer :quota_cost, null: false, default: 0
      t.json :response_headers
      t.text :response_body
      t.integer :duration_ms
      t.timestamps
    end
  end
end
