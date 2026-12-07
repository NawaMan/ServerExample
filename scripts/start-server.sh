#!/usr/bin/env bash
# start-server.sh — the back end in the BACKGROUND, for `just demo` (everything at once, for CI).
# Day to day, `just server` runs it in the foreground instead, its log on your screen.
# Here its log is .tmp/server.log; scripts/stop-server.sh stops it.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/sandbox.sh
mkdir -p .tmp

if [[ -f .tmp/server.pid ]] && kill -0 "$(cat .tmp/server.pid)" 2>/dev/null; then
    echo "start-server: already running."
    exit 0
fi

folio exec -s --use @myapp --vars server.vars -- python3 server.py > .tmp/server.log 2>&1 &
echo $! > .tmp/server.pid

for _ in $(seq 20); do
    if curl -fsS http://localhost:8080/health > /dev/null 2>&1; then
        echo "start-server: up on :8080 (log: .tmp/server.log)"
        exit 0
    fi
    kill -0 "$(cat .tmp/server.pid)" 2>/dev/null || break
    sleep 0.5
done
echo "start-server: it did not come up; the log:" >&2
cat .tmp/server.log >&2
exit 1
