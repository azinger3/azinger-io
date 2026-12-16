# Landing

Private data and deployment configuration live in `~/azinger.io/landing`:
`db/` for SQLite databases, `files/` for Active Storage uploads, `log/` for
logs, `secrets/` for `master.key` and `credentials.yml.enc`, and `iac/` for
the Compose and Pulumi projects. `config/` is reserved for private
configuration. Back up these directories privately; for consistent SQLite
backups stop the app or use SQLite's backup facility.

## Production

With Docker Desktop running, from the repository root:

```sh
./landing_prod_start.sh    # build and start
./landing_prod_stop.sh     # stop without deleting data
./landing_log_tail.sh      # follow Rails production log
./landing_log_clear.sh     # truncate Rails production log
```

The app listens on port 3000 and the Compose file is
`~/azinger.io/landing/iac/compose.yaml`. The container mounts the database,
files, logs, and credentials from the private directory; secrets are read-only.
The image is `azinger-io-landing:main`, and the container is
`azinger-io-landing-main-container`. Docker output includes Puma logs.

For direct Compose commands, from the repository root:

```sh
export LANDING_APP_DIR="$PWD/landing"
docker compose --project-directory "$LANDING_APP_DIR" \
  -f "${LANDING_DATA_ROOT:-$HOME/azinger.io/landing}/iac/compose.yaml" logs -f
```

Set `LANDING_DATA_ROOT` to use another private root (including its `iac/`
directory), and optionally `LANDING_PORT` to change the host port. Local Rails
also supports `LANDING_DB_DIR`, `LANDING_FILES_DIR`, `LANDING_LOG_DIR`, and
`LANDING_SECRETS_DIR` overrides. Never commit credentials or runtime data.
Removing a file from the current checkout does not remove it from Git history;
review prior history and rotate any credentials that may have been exposed.

Solid Queue is not used; jobs run in-process and are not persisted across
restarts. An existing `production_queue.sqlite3` is left untouched.

## Local development

Run `./landing_preview_start.sh` from the repository root for port 3001, or
pass `-p <port>` for another port. Run `bin/rails db:prepare` from `landing/`
if necessary. Development and production databases and logs are separate;
the test database and `files/test/` are disposable. Follow the development
log with `./landing_log_tail.sh development`.

The TV tile opens `http://localhost:3003/channels` in development. Start the
Channels local preview separately; in production, the tile links to `/channels`.

The Cloudflare tunnel can continue to point to `localhost:3000` while the
preview runs on port 3001.

## Link preview

The home page advertises `https://azinger.io/share-preview.png` for messaging
and social apps. After editing `public/share-preview.svg`, regenerate the PNG
on macOS with:

```sh
sips -s format png public/share-preview.svg --out public/share-preview.png
```

Rebuild the production image to publish changes. Messaging apps and CDNs may
cache previews; ensure the public page and image are accessible to crawlers.
