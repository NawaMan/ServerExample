#!/usr/bin/env bash
# stop-server.sh — stop the back end that scripts/start-server.sh started.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -f .tmp/server.pid ]] && kill "$(cat .tmp/server.pid)" 2>/dev/null; then
    echo "stop-server: stopped."
else
    echo "stop-server: not running."
fi
rm -f .tmp/server.pid
