#!/usr/bin/env bash
# client.sh — the example client (client/client.py), dev only, in the background.
#
#     scripts/client.sh start    with what test-client.vars sets; its log in .tmp/client.log
#     scripts/client.sh stop
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/sandbox.sh
mkdir -p .tmp

running() { [[ -f .tmp/client.pid ]] && kill -0 "$(cat .tmp/client.pid)" 2>/dev/null; }

case ${1:-} in
    start)
        if running; then echo "client: already running (just client-stop)."; exit 0; fi
        folio exec -s --use @myapp --vars test-client.vars -- python3 client/client.py > .tmp/client.log 2>&1 &
        echo $! > .tmp/client.pid
        for _ in $(seq 20); do
            curl -fsS http://localhost:8081/client-info > /dev/null 2>&1 && { echo "client: up on :8081 (log: .tmp/client.log)"; exit 0; }
            running || break
            sleep 0.5
        done
        echo "client: it did not come up; the log:" >&2
        cat .tmp/client.log >&2
        exit 1 ;;
    stop)
        if running && kill "$(cat .tmp/client.pid)"; then echo "client: stopped."; else echo "client: not running."; fi
        rm -f .tmp/client.pid ;;
    *)  echo "usage: scripts/client.sh start|stop" >&2; exit 2 ;;
esac
