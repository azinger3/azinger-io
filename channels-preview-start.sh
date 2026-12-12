#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/channels"
exec ./bin/rails server -p 3003 "$@"
