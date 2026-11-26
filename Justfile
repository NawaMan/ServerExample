# ServerExample — a back end whose configuration comes from Folio, developed in a CodingBooth.
# https://just.systems
#
#   ./booth             open the booth (the first time builds it: a few minutes)
#   just                inside it: the lessons, by chapter; just <lesson> runs one
#
# The story: this project is the back end. In prod its database and its clients are elsewhere;
# in dev, the booth holds a dev database and an example client. server.vars is the same in both;
# test-client.vars is dev only.
#
# `just server` runs in the foreground, its log on the screen: open a second shell for the rest
# (./booth again, or just shell, from the host). Each lesson says what it shows, prints every
# command before it runs it, and ends with what to notice (scripts/lessons.sh).
#
# Created from `booth just-init`
# (https://github.com/NawaMan/CodingBooth/blob/main/docs/just/Justfile).

booth        := env("BOOTH", "./booth")
own-booth    := if justfile_directory() == "/home/coder/code" { "true" } else if path_exists(justfile_directory() / ".booth") == "true" { "false" } else { "true" }
run-in-booth := if env("BOOTH_CONTAINER_NAME", "") == "" { booth + " exec --run --" } else if own-booth == "true" { "" } else { "echo 'just: " + file_name(justfile_directory()) + " has its own booth, and this is the " + env("BOOTH_CONTAINER_NAME") + " booth - exit it and run the recipe on the host.' >&2; exit 2;" }
run-on-host  := if env("BOOTH_CONTAINER_NAME", "") == "" { "" } else { "echo 'just: this recipe runs on the host - exit the booth and run it there.' >&2; exit 2;" }
lesson       := run-in-booth + " scripts/lessons.sh"

[private]
default:
    @echo "Start: ./booth, then just booth, just setup, just db-start, just server (a 2nd shell: just client-start, just test)."
    @just --list --unsorted --list-heading ''

# What the booth is, what runs in it, and where on your host.
[group('1 · start')]
booth:
    {{lesson}} booth

# Make a throwaway store in .sandbox/, with fake values (never touches yours).
[group('1 · start')]
setup:
    {{lesson}} setup

# Start the dev database, keeping what is in it.
[group('2 · dev database')]
db-start:
    {{lesson}} db-start

# Back to the save point: drop the app's database, seed it again.
[group('2 · dev database')]
db-reset:
    {{lesson}} db-reset

# Is it up, and what is in it.
[group('2 · dev database')]
db-status:
    {{lesson}} db-status

# Stop the dev database.
[group('2 · dev database')]
db-stop:
    {{lesson}} db-stop

# Run the server in dev mode, in the foreground, its log on the screen. Ctrl-C stops it.
[group('3 · server')]
server:
    {{lesson}} server

# Start the example client (dev only): the TODO page, on :8081.
[group('4 · example client')]
client-start:
    {{lesson}} client-start

# Stop the example client.
[group('4 · example client')]
client-stop:
    {{lesson}} client-stop

# The end-to-end test: log in with the dev/test password from the store, walk the TODO API.
[group('4 · example client')]
test:
    {{lesson}} test

# What is in the store: names, a text, a secret's metadata — never its value.
[group('5 · look')]
store:
    {{lesson}} store

# The two vars files: the names each process needs, and where each comes from.
[group('5 · look')]
vars:
    {{lesson}} vars

# Check how the vars files are written: no store needed, nothing read.
[group('5 · look')]
check:
    {{lesson}} check

# Where each variable would come from, for the server, the client and the seed. No value read.
[group('5 · look')]
names:
    {{lesson}} names

# Without -s, a vars file that names a secret is refused.
[group('6 · try')]
no-secrets:
    {{lesson}} no-secrets

# A typo in a vars file stops everything, saying the file and the line.
[group('6 · try')]
typo:
    {{lesson}} typo

# Your environment first: DB_HOST and API_URL for one run.
[group('6 · try')]
env-first:
    {{lesson}} env-first

# Somewhere with no store: export the test's items, run the test from that file alone.
[group('6 · try')]
elsewhere:
    {{lesson}} elsewhere

# How to use your own store instead of the demo one.
[group('6 · try')]
own-store:
    {{lesson}} own-store

# Everything at once, no pauses, the server in the background: for CI.
[group('7 · tidy')]
demo:
    {{run-in-booth}} bash -c 'scripts/demo-store.sh && scripts/db.sh reset && scripts/start-server.sh && scripts/client.sh start && scripts/lessons.sh test; status=$?; scripts/client.sh stop; scripts/stop-server.sh; exit $status'

# Stop the client and a background server; remove the demo store (.sandbox/) and .tmp/.
[group('7 · tidy')]
clean:
    {{run-in-booth}} bash -c 'scripts/client.sh stop; scripts/stop-server.sh; rm -rf .sandbox .tmp'

# Open a(nother) shell in this project's booth, starting it if needed.
[group('7 · tidy')]
shell:
    {{run-on-host}} {{booth}} shell --run
