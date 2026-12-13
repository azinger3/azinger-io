#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/channels"
export CHANNELS_APP_DIR="$PWD"
echo "Starting Channels on loopback; public access requires the configured HTTPS tunnel." >&2
exec docker compose --project-directory "$PWD" -f "${CHANNELS_DATA_ROOT:-$HOME/azinger.io/channels}/iac/compose.yaml" up -d --build --wait
