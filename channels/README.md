# Channels

## Local preview

This is a **localhost-only development preview**, not a production-ready
service. It includes a watcher library, video platform channel imports, channel
visibility settings, an installable-app shell, and device-lock instructions.
Sample videos are illustrations and cannot be played. Settings are shared by
the local preview household and persist in the development database.

Passkey authentication, invitations, recovery, automated background sync,
and multi-household support are **not implemented**. Admin tools are restricted
to the local preview user, not secured by a real login.
The preview routes return 404 outside development/test and reject non-loopback
clients and non-local hostnames. Do not deploy or expose this preview.
The iframe sandbox and device pinning are not guarantees of kid safety.

To run locally:

```sh
cd channels
bin/rails db:prepare
bin/rails db:seed
bin/rails server -b 127.0.0.1 -p 3003
```

Open <http://localhost:3003/channels>. If port 3003 is occupied, choose a
different port. The seed is idempotent and only creates sample data in
development.

## Video platform imports

Put `VIDEO_PLATFORM_API_KEY=your-key-here` in the private
`~/azinger.io/channels/secrets/keyvault.env` file (or provide the environment variable).
`CHANNELS_DATA_ROOT` changes the parent data root; `CHANNELS_SECRETS_DIR`
overrides the secrets directory directly.
The app reads the file on each request; an environment variable takes
precedence. The key stays server-side. Restrict it to YouTube Data API v3 in
Google Cloud and do not commit it. The file accepts a literal key, optionally
single- or double-quoted; it does not evaluate variables or shell commands.
The existing `YOUTUBE_API_KEY` name is also supported for compatibility; the
new name takes precedence when both are set in the same location.

Set `VIDEO_PLATFORM_API_BASE_URL=https://www.googleapis.com/youtube/v3` in
`~/azinger.io/channels/config/appconfig.env`, or provide it as an environment
variable. The URL must use HTTPS and cannot include credentials, a query, or a
fragment. The server sends the API key to this configured address, so only
use a trusted endpoint. `CHANNELS_DATA_ROOT` also changes this config file's
parent directory.

The current integration still uses YouTube's API format, player, thumbnails,
and Shorts behavior. Changing the base URL alone does not add support for a
different provider.

In Settings, enter a channel's `@handle` to import its latest 50 uploads.
The admin page includes a request collection with editable Braves examples for
channel details, playlist uploads, video details, and channel-scoped search.
Select a request and send it without entering data; the public example video
may eventually become unavailable. Recent requests can be inspected or replayed,
and imported channels can be manually resynced.
A successful `channels.list` response with `part=snippet,contentDetails`
can import its first channel. Other response types are inspection-only.
There is no automatic polling yet.

Short embeddable videos are checked through YouTube's public `/shorts/` endpoint;
if that check fails or YouTube blocks it, the import fails without changing the
library. Non-embeddable videos are hidden. The request history retains the
latest 200 responses in the private database; quota counts are tracked
separately by Pacific day. The displayed limits are local estimates based on
the default Google quotas and do not include requests made outside this app.
Failed or timed-out calls count conservatively against the local estimate.

## Brand assets

The flat rainbow lightning mark is available as a transparent SVG in
`public/channels-assets/mark.svg`; `public/icon.svg` adds a dark background.
`public/channels-assets/ui-icons.svg` contains reusable home, channels, shorts,
play, settings, and lock symbols. The PWA and Apple home-screen PNGs are
generated from `public/icon.svg`. On macOS, regenerate them after editing it:

```sh
sips -s format png --resampleHeightWidth 512 512 public/icon.svg --out public/icon.png
sips -s format png --resampleHeightWidth 192 192 public/icon.svg --out public/icon-192.png
sips -s format png --resampleHeightWidth 180 180 public/icon.svg --out public/apple-touch-icon.png
```

Keep the mark inside the center 80% of the square for maskable app icons.

Runtime data and deployment configuration are private and live under
`~/azinger.io/channels`, outside this checkout:

- `db/`: SQLite databases, including a separate disposable test database.
- `files/`: Active Storage uploads; tests use `files/test/` and clear it.
- `log/`: Rails logs.
- `secrets/`: `keyvault.env`, `master.key`, and `credentials.yml.enc`; back them up privately.
- `iac/`: the private Docker Compose configuration and generated Kamal
  templates. The Kamal templates need configuration before use.
- `config/`: `appconfig.env` for non-secret application settings.

With Docker Desktop running, use these scripts from the repository root:

```sh
./channels-prod-start.sh          # build, start, and wait for health on port 3002
./channels-prod-stop.sh           # stop without deleting data
./channels-log-tail.sh            # follow the production Rails log
./channels-log-tail.sh development
./channels-log-clear.sh           # truncate the production Rails log
./channels-preview-start.sh       # development server on port 3003
```

For development, install the gems and run `bin/rails db:prepare` from
`channels/` first if needed. Pass `-p <port>` to the preview script to use a
different port. The production container also logs to Docker output. Set
`CHANNELS_PORT` to change its host port.

Set `CHANNELS_DATA_ROOT` to use another root. `CHANNELS_DB_DIR`,
`CHANNELS_FILES_DIR`, `CHANNELS_LOG_DIR`, and `CHANNELS_SECRETS_DIR` override
individual directories for local Rails; Compose uses the directories beneath
`CHANNELS_DATA_ROOT`, including its `iac/compose.yaml`. The test database is disposable; do not point it at
production data. A fresh checkout needs its own private Rails credentials;
never commit keys, encrypted credentials, databases, logs, or deployment state.
