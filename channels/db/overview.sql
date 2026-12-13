-- sqlite
-- Select and run individual statements against the development database.
-- Results may contain private data; do not share or commit query output.

-- List all application and Rails tables.
SELECT name
FROM sqlite_schema
WHERE type = 'table' AND substr(name, 1, 7) <> 'sqlite_'
ORDER BY name;

-- Application tables
SELECT * FROM channels ORDER BY 1 DESC LIMIT 100;
SELECT * FROM credentials ORDER BY 1 DESC LIMIT 100;
SELECT * FROM invite_codes ORDER BY 1 DESC LIMIT 100;
SELECT * FROM invitation_rate_limits ORDER BY 1 DESC LIMIT 100;
SELECT id, user_id, expires_at, created_at, updated_at FROM login_sessions ORDER BY 1 DESC LIMIT 100;
SELECT id, purpose, user_id, invite_code_id, expires_at, consumed_at, created_at, updated_at FROM passkey_challenges ORDER BY 1 DESC LIMIT 100;
SELECT * FROM user_channels ORDER BY 1 DESC LIMIT 100;
SELECT * FROM users ORDER BY 1 DESC LIMIT 100;
SELECT * FROM video_platform_quota_days ORDER BY 1 DESC LIMIT 100;
SELECT * FROM videos ORDER BY 1 DESC LIMIT 100;

-- Rails bookkeeping tables
SELECT * FROM ar_internal_metadata ORDER BY 1 DESC LIMIT 100;
SELECT * FROM schema_migrations ORDER BY 1 DESC LIMIT 100;

-- Logs
SELECT id
    ,triggered_by_user_id
    ,endpoint
    ,request_url
    ,query_params
    ,http_status
    ,quota_cost
    ,response_headers
    ,duration_ms
    ,created_at
    ,updated_at 
FROM api_request_logs ORDER BY 1 DESC LIMIT 100;