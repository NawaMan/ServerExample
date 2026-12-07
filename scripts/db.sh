#!/usr/bin/env bash
# db.sh — the dev database (the booth's own Postgres). Dev only: in prod the database is elsewhere,
# and the server finds it through server.vars.
#
#     scripts/db.sh start    start it (the booth starts it too, when the booth starts), make sure the
#                            app's role needs its password, and seed: what is there is kept
#     scripts/db.sh reset    back to the save point: drop the app's database, then seed it again
#     scripts/db.sh stop     stop it
#     scripts/db.sh status   is it up, and what is in the app's database
#
# The seed takes server.vars and test-client.vars (seed.py); the rest takes one or two texts,
# named on the command line (folio exec VAR=<name>).
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/sandbox.sh

PG_VER=$(pg_config --version | grep -oP '\d+' | head -1)
PG_BIN=/usr/lib/postgresql/$PG_VER/bin
PG_DATA=/var/lib/postgresql/$PG_VER/main
pg() { sudo -u postgres "$PG_BIN/pg_ctl" -D "$PG_DATA" "$@"; }
up() { pg_isready -q -h localhost; }

start() {
    if ! up; then
        if pg status > /dev/null 2>&1; then
            # Running, not answering yet: the booth starts it too, when the booth starts — and after
            # a booth that was not stopped cleanly, it recovers first. A second start would fail.
            echo "db: Postgres is starting (the booth starts it); waiting for it…"
        else
            pg -l /var/log/postgresql/postgresql.log start > /dev/null
        fi
        for _ in $(seq 60); do up && break; sleep 0.5; done
        up || { echo "db: Postgres did not start; see /var/log/postgresql/postgresql.log" >&2; exit 1; }
    fi
    echo "db: Postgres is up."
    folio exec DB_USER=@myapp/db/user -- scripts/db-auth.sh
}

seed() {
    folio exec -s --use @myapp --vars server.vars --vars test-client.vars -- python3 seed.py "$@"
}

case ${1:-} in
    start)  start; seed ;;
    reset)  start; seed --reset ;;
    stop)   if up; then pg stop -m fast > /dev/null; echo "db: Postgres stopped."; else echo "db: Postgres is not running."; fi ;;
    status)
        if ! up; then echo "db: Postgres is not running (just db-start)."; exit 0; fi
        echo "db: Postgres is up."
        folio exec DB_NAME=@myapp/db/name -- bash -c '
            if [[ $(psql -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '\''$DB_NAME'\''") != 1 ]]; then
                echo "db: no database $DB_NAME yet (just db-reset)."
            else
                psql -d "$DB_NAME" -tA -F " " -c "SELECT '\''db: '\'' || current_database() || '\'':'\'',
                    (SELECT count(*) FROM users) || '\'' user(s),'\'', (SELECT count(*) FROM todos) || '\'' TODO(s)'\''"
            fi' ;;
    *)      echo "usage: scripts/db.sh start|reset|stop|status" >&2; exit 2 ;;
esac
