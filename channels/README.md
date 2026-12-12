# Channels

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
