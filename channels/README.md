# Channels

## Local preview

This is a **localhost-only development preview**, not a production-ready
service. It includes a sample watcher library, channel visibility settings,
an installable-app shell, and device-lock instructions. Sample videos are
illustrations and cannot be played. Settings are shared by the local preview
household and persist in the development database.

Passkey authentication, invitations, recovery, the YouTube API explorer and
sync, quota tracking, live content, and multi-household support are **not
implemented**. The admin page is a placeholder, not a protected admin console.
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
development. No YouTube API key is currently read or required.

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
- `secrets/`: `master.key` and `credentials.yml.enc`; back both up privately.
- `iac/`: the private Docker Compose configuration and generated Kamal
  templates. The Kamal templates need configuration before use.
- `config/`: reserved for private configuration.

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
