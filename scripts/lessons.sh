#!/usr/bin/env bash
# lessons.sh — the learner's steps, one function each, run by the Justfile:
#
#     scripts/lessons.sh <lesson>      (just <lesson>)
#
# Each lesson says what it shows, prints every command before it runs it (`$ …`), and ends with
# what to notice. Run them inside the booth (`./booth`). They use the demo store in ./.sandbox
# when there is one (scripts/sandbox.sh), else your own store.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/sandbox.sh

# --- how a lesson talks ----------------------------------------------------------------------

if [[ -t 1 ]]; then B=$'\e[1m' D=$'\e[2m' C=$'\e[36m' Y=$'\e[33m' R=$'\e[0m'; else B="" D="" C="" Y="" R=""; fi

title() { printf '\n%s== %s ==%s\n' "$B" "$*" "$R"; }
say()   { printf '%s\n' "$*"; }
note()  { printf '%s👉 %s%s\n' "$Y" "$*" "$R"; }
# show <command>: print a command, without running it.
show()  { printf '\n%s$ %s%s\n' "$C" "$*" "$R"; }
# run <command>: show it, then run it; a failing command is shown, not fatal (some lessons fail
# on purpose).
run()   { show "$*"; bash -c "source scripts/sandbox.sh; $*" || printf '%s[exit %s]%s\n' "$D" "$?" "$R"; }

host_url() { printf 'http://localhost:%s/' "$(( ${BOOTH_HOST_PORT:-10000} + $1 ))"; }
server_up() { curl -fsS http://localhost:8080/health > /dev/null 2>&1; }
need_store() {
    source scripts/sandbox.sh # again: a lesson before this one (setup) may have just made it
    if ! folio check vars server.vars test-client.vars > /dev/null 2>&1; then
        say "This folio ($(folio version)) cannot read the vars files: they use @{=…}, from Folio 2.3.0."
        say "Until it is released, copy EnvFolio's folio (its main branch) to .folio-dev/folio, on the host."
        exit 1
    fi
    folio ls @myapp > /dev/null 2>&1 && folio info company/support-email > /dev/null 2>&1 && return 0
    say "There is no store with the items under @myapp/ and company/support-email yet. Make the demo one first:  just setup"
    exit 1
}
need_server() {
    server_up && return 0
    say "The server is not running. In another shell (./booth, or just shell): just server"
    exit 1
}

# --- 1 · start -------------------------------------------------------------------------------

l_booth() {
    title "The booth"
    say "You are in a CodingBooth: a container made for this project, from .booth/Boothfile."
    say "Your project folder is mounted at $PWD, so what you edit on the host is here too."
    run 'folio version; python3 --version; psql --version'
    say ""
    say "This project is the back end. In dev, the booth also holds what prod has elsewhere:"
    say "  the dev database   Postgres, in here                     just db-start"
    say "  the server         :8080 → on your host $(host_url 80)   just server"
    say "  the example client :8081 → on your host $(host_url 81)   just client-start"
    note "just server holds its shell, to show its log. Open a second one for the rest: ./booth again (or just shell), from the host."
    note "Nothing here is installed on your host. booth--info tells you more; exit leaves; ./booth brings you back."
}

l_setup() {
    title "A throwaway store"
    say "Folio keeps texts and secrets in a store, encrypted to a GPG key. To try it without"
    say "touching your own, this makes a demo one in .sandbox/, with its own key and fake values."
    run scripts/demo-store.sh
    note "The recipes use .sandbox/ while it is there (scripts/sandbox.sh). just clean removes it."
}

# --- 2 · the dev database --------------------------------------------------------------------

l_db-start() {
    need_store
    title "Start the dev database"
    say "The booth's own Postgres. Starting it keeps what is in it, and seeds what is missing."
    run 'scripts/db.sh start'
    note "In prod the database is elsewhere: the same server.vars, other values for DB_HOST, DB_PASSWORD…"
}

l_db-reset() {
    need_store
    title "Back to the save point"
    say "Drop the app's database, then seed it again: the tables, the test user, its starter TODOs."
    run 'scripts/db.sh reset'
    note "The seed takes both files: folio exec -s --use @myapp --vars server.vars --vars test-client.vars -- python3 seed.py --reset"
    note "The users table holds a salt and a hash for the test user — never its password (passwords.py)."
}

l_db-status() {
    need_store
    title "The dev database"
    run 'scripts/db.sh status'
}

l_db-stop() {
    title "Stop the dev database"
    run 'scripts/db.sh stop'
    note "The server answers 503 while it is down: try just test now. just db-start brings it back, as it was."
}

# --- 3 · the server --------------------------------------------------------------------------

l_server() {
    need_store
    title "The server, in dev mode"
    say "In the foreground, its log on this screen, at the debug level: who logged in, what changed."
    say "Never a password, a token or a value. Ctrl-C stops it."
    if ! pg_isready -q -h localhost; then say "(The dev database is not up: just db-start, or the server answers 503.)"; fi
    say ""
    say "Open a second shell for the client and the test: ./booth again (or just shell), from the host."
    show 'LOG_LEVEL=debug folio exec -s --use @myapp --vars server.vars -- python3 server.py'
    echo
    LOG_LEVEL=debug exec folio exec -s --use @myapp --vars server.vars -- python3 server.py
}

# --- 4 · the example client (dev only) -------------------------------------------------------

l_client-start() {
    need_store
    title "The example client"
    say "A small process on :8081 that serves the TODO page and forwards its /api/… calls to the"
    say "server — as a real front end would, from somewhere else."
    run 'scripts/client.sh start'
    say ""
    say "Open the page and log in as the test user — the demo password is hunter2:"
    say "  $(host_url 81)"
    note "It runs with test-client.vars: the server's address, its own port, the test user. Dev only."
    server_up || note "The server is not running yet: the page will say so. just server, in another shell."
}

l_client-stop() {
    run 'scripts/client.sh stop'
}

l_test() {
    need_server
    title "The end-to-end test"
    say "It logs in with the dev/test password from the store — no one types it, it is not in the code —"
    say "and walks the TODO API. Watch the server's shell: each request shows there."
    run 'folio exec -s --use @myapp --vars test-client.vars -- python3 client/e2e_test.py'
    note "In CI it would do the same: the test login from Folio, not from a file in the repository."
}

# --- 5 · look --------------------------------------------------------------------------------

l_store() {
    need_store
    title "What is in the store"
    say "Names, never values. On a screen that draws them, 📄 is a text (plain, signed), 🔑 a secret"
    say "(encrypted); in a pipe, (T) and (S):"
    run 'folio ls'
    say ""
    say "A text can be shown as it is:"
    run 'folio show text @myapp/db/name'
    say ""
    say "Of a secret, folio info tells everything but its value:"
    run 'folio info @myapp/db/password'
    note "folio show secret <name> would print the value — on your screen. The server never needs that."
}

l_vars() {
    title "The vars files"
    say "What each process needs, by its own names, and where each value comes from."
    say "@{name} is an item of the store, \${NAME} a variable of your environment, :- a fallback."
    say "They name no namespace: the runs pick it, with --use @myapp (where this project's items are)."
    run 'cat server.vars'
    run 'cat test-client.vars'
    note "No value in them, so they are committed with the code — unlike a .env."
    note "server.vars is the same in dev and prod; test-client.vars is dev only."
}

l_check() {
    title "Check the files"
    say "How they are written: no store needed, nothing read. Fits in CI or an editor's save hook."
    run 'folio check vars server.vars test-client.vars'
}

l_names() {
    need_store
    title "Where each variable would come from"
    say "Against the store, still reading no value: [name(S)] a secret, [name(T)] a text."
    say ""
    say "The server:"
    run 'folio exec -s --use @myapp --names --vars server.vars'
    say ""
    say "The example client and the test:"
    run 'folio exec -s --use @myapp --names --vars test-client.vars'
    say ""
    say "The seed takes both files, the later one winning where they overlap:"
    run 'folio exec -s --use @myapp --names --vars server.vars --vars test-client.vars'
    note "The client never gets DB_PASSWORD, PASSWORD_PEPPER or TOKEN_KEY; the server never gets TEST_PASSWORD."
}

# --- 6 · try ---------------------------------------------------------------------------------

l_no-secrets() {
    need_store
    title "Secrets only when you ask"
    say "Without -s (--secrets), a vars file that names a secret stops, before anything runs:"
    run 'folio exec --use @myapp --vars server.vars -- python3 server.py'
    note "Texts load by default; a secret always needs -s, so it never goes out by accident."
    note "With --use, Folio leaves the namespace's secrets out before it reads the file, so it says the item is not in the store."
}

l_typo() {
    need_store
    title "A typo"
    say "A copy of server.vars with auth/pepper typed auth/peper:"
    mkdir -p .tmp
    sed 's|@{auth/pepper}|@{auth/peper}|' server.vars > .tmp/typo.vars
    run 'grep peper .tmp/typo.vars'
    run 'folio exec -s --use @myapp --names --vars .tmp/typo.vars'
    note "Everything stops before anything is read, saying the file and the line."
}

l_env-first() {
    need_store
    title "Your environment first"
    say "server.vars says @{=db/*}: for each item under db/, the variable it names"
    say "(db/host is DB_HOST: upper case, / as _) when it is set, else the store's."
    run 'folio exec -s --use @myapp --names --vars server.vars | sed "/^Only for/q" | grep DB_'
    run 'DB_HOST=db.test.internal folio exec -s --use @myapp --names --vars server.vars | sed "/^Only for/q" | grep DB_'
    say ""
    say "The same for the test's API_URL, for one run:"
    if server_up; then
        run 'API_URL=http://127.0.0.1:8080 folio exec -s --use @myapp --vars test-client.vars -- python3 client/e2e_test.py | tail -1'
    else
        say "(just server, in another shell, to run it)"
    fi
    note "@{=db/host} is \${DB_HOST:-@{db/host}}, written once; the folder's * does it for all four."
    note "Mind what your shell exports: an export DB_HOST=… left in ~/.bashrc wins over the store too."
}

l_elsewhere() {
    need_store
    need_server
    title "Somewhere with no store"
    say "export --vars takes just the items a vars file names into one file, locked with a passphrase"
    say "(here a demo one). Then exec --from runs with that file: no store, no keyring needed."
    say "That is also how prod can get server.vars's values: a file of its own, made from its own store."
    mkdir -p .tmp
    rm -f .tmp/test-client.folio # a new one each time: export does not overwrite a file
    run "folio export -q -s --use @myapp --vars test-client.vars -o .tmp/test-client.folio --file-passphrase-stdin < <(printf 'demo-export-pass\n')"
    run 'ls -l .tmp/test-client.folio'
    say ""
    say "Now with an empty store folder and an empty GPG home — as on a CI runner:"
    run "rm -rf .tmp/nowhere; mkdir -p -m 700 .tmp/nowhere/gnupg; FOLIO_STORE_DIR=.tmp/nowhere/store GNUPGHOME=.tmp/nowhere/gnupg folio exec -s --from .tmp/test-client.folio --file-passphrase-fd 3 --vars test-client.vars -- python3 client/e2e_test.py 3< <(printf 'demo-export-pass\n') | tail -1"
    note "Bring the file and its passphrase by different routes. The same vars file works in both places."
}

l_own-store() {
    title "With your own store"
    say "just clean removes the demo store; from then on the recipes use yours. Put in the same names:"
    say ""
    say "  folio insert text   -t localhost @myapp/db/host"
    say "  folio insert text   -t myapp_dev @myapp/db/name"
    say "  folio insert text   -t app       @myapp/db/user"
    say "  folio insert secret              @myapp/db/password"
    say "  folio insert secret              @myapp/auth/pepper"
    say "  folio insert secret              @myapp/auth/token-key"
    say "  folio insert text   -t alice     @myapp/test-user/name"
    say "  folio insert secret              @myapp/test-user/password"
    say "  folio insert text   -t you@example.com company/support-email   # shared by your projects: outside @myapp"
    say ""
    note "Inside the booth the store lives in the container unless the booth keeps it: see CodingBooth's envfolio setup."
}

[[ $# -eq 1 && $(type -t "l_$1") == function ]] || { echo "usage: scripts/lessons.sh <lesson>" >&2; exit 2; }
"l_$1"
