#!/usr/bin/env bash
# start-server.sh — start the back end in the background, with what server.vars sets.
# Its log is .tmp/server.log (method, path and status only); scripts/stop-server.sh stops it.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/sandbox.sh
mkdir -p .tmp

if [[ -f .tmp/server.pid ]] && kill -0 "$(cat .tmp/server.pid)" 2>/dev/null; then
    echo "start-server: already running (just stop)."
    exit 0
fi

# The password rule needs DB_USER only: one text, named on the command line.
folio exec DB_USER=myapp/db/user -- scripts/db-auth.sh
folio exec -s --vars server.vars -- python3 server.py > .tmp/server.log 2>&1 &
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
