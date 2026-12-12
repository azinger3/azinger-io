#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/landing"
export LANDING_APP_DIR="$PWD"
exec docker compose --project-directory "$PWD" -f "${LANDING_DATA_ROOT:-$HOME/azinger.io/landing}/iac/compose.yaml" down --remove-orphans
