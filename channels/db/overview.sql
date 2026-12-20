-- sqlite
-- Select and run individual statements against the development database.
-- Results may contain private data; do not share or commit query output.

-- List all application and Rails tables.
SELECT name
FROM sqlite_schema
WHERE type = 'table' AND substr(name, 1, 7) <> 'sqlite_'
ORDER BY name
LIMIT 100;

-- Application tables (development database or production primary database)
SELECT id, triggered_by_user_id, endpoint, request_url, query_params, http_status,
       quota_cost, response_headers, duration_ms, created_at, updated_at
FROM api_request_logs ORDER BY 1 DESC LIMIT 100;
SELECT * FROM channel_imports ORDER BY 1 DESC LIMIT 100;
SELECT * FROM channels ORDER BY 1 DESC LIMIT 100;
SELECT * FROM developer_rate_limits ORDER BY 1 DESC LIMIT 100;
SELECT id, expires_at, created_at, updated_at FROM developer_sessions ORDER BY 1 DESC LIMIT 100;
SELECT * FROM family_profiles ORDER BY 1 DESC LIMIT 100;
SELECT * FROM invitation_rate_limits ORDER BY 1 DESC LIMIT 100;
SELECT id, created_by_id, used_by_id, expires_at, revoked_at, created_at, updated_at,
       invited_user_id, registration_code_expires_at
FROM invite_codes ORDER BY 1 DESC LIMIT 100;
SELECT id, user_id, expires_at, created_at, updated_at, family_profile_id, parent_unlocked_until
FROM login_sessions ORDER BY 1 DESC LIMIT 100;
SELECT * FROM support_accesses ORDER BY 1 DESC LIMIT 100;
SELECT * FROM user_channels ORDER BY 1 DESC LIMIT 100;
SELECT id, email, display_name, admin, created_at, updated_at, whitelist_owner_id,
       username, pin_failures, pin_locked_until, registered_at
FROM users ORDER BY 1 DESC LIMIT 100;
SELECT * FROM video_platform_quota_days ORDER BY 1 DESC LIMIT 100;
SELECT * FROM videos ORDER BY 1 DESC LIMIT 100;
SELECT * FROM waitlist_entries ORDER BY 1 DESC LIMIT 100;

-- Rails bookkeeping tables (present in each database)
SELECT * FROM ar_internal_metadata ORDER BY 1 DESC LIMIT 100;
SELECT * FROM schema_migrations ORDER BY 1 DESC LIMIT 100;

-- Solid Queue tables (production queue database)
SELECT * FROM solid_queue_batch_executions ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_batches ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_blocked_executions ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_claimed_executions ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_failed_executions ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_jobs ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_pauses ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_processes ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_ready_executions ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_recurring_executions ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_recurring_tasks ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_scheduled_executions ORDER BY 1 DESC LIMIT 100;
SELECT * FROM solid_queue_semaphores ORDER BY 1 DESC LIMIT 100;

-- Solid Cache table (production cache database)
SELECT * FROM solid_cache_entries ORDER BY 1 DESC LIMIT 100;

-- Solid Cable table (production cable database)
SELECT * FROM solid_cable_messages ORDER BY 1 DESC LIMIT 100;