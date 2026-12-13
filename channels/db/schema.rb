# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_13_020000) do
  create_table "api_request_logs", force: :cascade do |t|
    t.integer "triggered_by_user_id"
    t.string "endpoint", null: false
    t.text "request_url"
    t.json "query_params"
    t.integer "http_status"
    t.integer "quota_cost", default: 0, null: false
    t.json "response_headers"
    t.text "response_body"
    t.integer "duration_ms"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["triggered_by_user_id"], name: "index_api_request_logs_on_triggered_by_user_id"
  end

  create_table "channel_imports", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "kind", null: false
    t.string "target", null: false
    t.string "status", default: "queued", null: false
    t.string "job_id"
    t.string "result_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "kind", "target"], name: "index_active_channel_imports", unique: true, where: "status IN ('queued', 'running')"
    t.index ["user_id"], name: "index_channel_imports_on_user_id"
  end

  create_table "channels", force: :cascade do |t|
    t.string "video_platform_channel_id", null: false
    t.string "uploads_playlist_id"
    t.string "title", null: false
    t.string "handle"
    t.string "avatar_url"
    t.datetime "last_synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["video_platform_channel_id"], name: "index_channels_on_video_platform_channel_id", unique: true
  end

  create_table "credentials", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "external_id", null: false
    t.text "public_key", null: false
    t.string "nickname"
    t.integer "sign_count", default: 0, null: false
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["external_id"], name: "index_credentials_on_external_id", unique: true
    t.index ["user_id"], name: "index_credentials_on_user_id"
  end

  create_table "developer_rate_limits", force: :cascade do |t|
    t.integer "attempts", default: 0, null: false
    t.datetime "window_started_at", null: false
  end

  create_table "developer_sessions", force: :cascade do |t|
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_developer_sessions_on_token_digest", unique: true
  end

  create_table "family_profiles", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "name", null: false
    t.integer "avatar_color", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_family_profiles_on_user_id"
  end

  create_table "family_requests", force: :cascade do |t|
    t.string "family_name", null: false
    t.string "contact_email", null: false
    t.string "status", default: "pending", null: false
    t.integer "invited_user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invited_user_id"], name: "index_family_requests_on_invited_user_id"
  end

  create_table "invitation_rate_limits", force: :cascade do |t|
    t.integer "attempts", default: 0, null: false
    t.datetime "window_started_at", null: false
  end

  create_table "invite_codes", force: :cascade do |t|
    t.string "code", null: false
    t.integer "created_by_id"
    t.integer "used_by_id"
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "invited_user_id"
    t.string "registration_code_digest"
    t.datetime "registration_code_expires_at"
    t.index ["code"], name: "index_invite_codes_on_code", unique: true
    t.index ["created_by_id"], name: "index_invite_codes_on_created_by_id"
    t.index ["invited_user_id"], name: "index_invite_codes_on_invited_user_id"
    t.index ["registration_code_digest"], name: "index_invite_codes_on_registration_code_digest", unique: true
    t.index ["used_by_id"], name: "index_invite_codes_on_used_by_id"
  end

  create_table "login_sessions", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "family_profile_id"
    t.datetime "parent_unlocked_until"
    t.datetime "pin_reset_authorized_until"
    t.index ["family_profile_id"], name: "index_login_sessions_on_family_profile_id"
    t.index ["token_digest"], name: "index_login_sessions_on_token_digest", unique: true
    t.index ["user_id"], name: "index_login_sessions_on_user_id"
  end

  create_table "passkey_challenges", force: :cascade do |t|
    t.string "challenge", null: false
    t.string "purpose", null: false
    t.integer "invite_code_id"
    t.datetime "expires_at", null: false
    t.datetime "consumed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id"
    t.string "pending_username"
    t.index ["invite_code_id"], name: "index_passkey_challenges_on_invite_code_id"
    t.index ["user_id"], name: "index_passkey_challenges_on_user_id"
  end

  create_table "support_accesses", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "action", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_support_accesses_on_user_id"
  end

  create_table "user_channels", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "channel_id", null: false
    t.integer "position", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["channel_id"], name: "index_user_channels_on_channel_id"
    t.index ["user_id", "channel_id"], name: "index_user_channels_on_user_id_and_channel_id", unique: true
    t.index ["user_id"], name: "index_user_channels_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", null: false
    t.string "display_name", null: false
    t.string "webauthn_id"
    t.string "recovery_code_digest"
    t.boolean "admin", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "whitelist_owner_id"
    t.string "username"
    t.string "parent_pin_digest"
    t.integer "pin_failures", default: 0, null: false
    t.datetime "pin_locked_until"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["username"], name: "index_users_on_username", unique: true
    t.index ["webauthn_id"], name: "index_users_on_webauthn_id", unique: true
    t.index ["whitelist_owner_id"], name: "index_users_on_whitelist_owner_id"
  end

  create_table "video_platform_quota_days", force: :cascade do |t|
    t.date "day", null: false
    t.integer "units", default: 0, null: false
    t.integer "searches", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["day"], name: "index_video_platform_quota_days_on_day", unique: true
  end

  create_table "videos", force: :cascade do |t|
    t.integer "channel_id", null: false
    t.string "video_platform_video_id"
    t.string "title", null: false
    t.string "thumbnail_url"
    t.integer "duration_seconds"
    t.boolean "is_short", default: false, null: false
    t.boolean "embeddable", default: true, null: false
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["channel_id"], name: "index_videos_on_channel_id"
    t.index ["is_short"], name: "index_videos_on_is_short"
    t.index ["video_platform_video_id"], name: "index_videos_on_video_platform_video_id", unique: true
  end

  add_foreign_key "api_request_logs", "users", column: "triggered_by_user_id"
  add_foreign_key "channel_imports", "users"
  add_foreign_key "credentials", "users"
  add_foreign_key "family_profiles", "users"
  add_foreign_key "family_requests", "users", column: "invited_user_id"
  add_foreign_key "invite_codes", "users", column: "created_by_id"
  add_foreign_key "invite_codes", "users", column: "invited_user_id"
  add_foreign_key "invite_codes", "users", column: "used_by_id"
  add_foreign_key "login_sessions", "family_profiles"
  add_foreign_key "login_sessions", "users"
  add_foreign_key "passkey_challenges", "invite_codes"
  add_foreign_key "passkey_challenges", "users"
  add_foreign_key "support_accesses", "users"
  add_foreign_key "user_channels", "channels"
  add_foreign_key "user_channels", "users"
  add_foreign_key "users", "users", column: "whitelist_owner_id"
  add_foreign_key "videos", "channels"
end
