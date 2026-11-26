# ServerExample's commands - run `just` to list them.  https://just.systems
#
# Open the booth first (`./booth`) and run them inside it: the server runs in the background,
# and a recipe run from the host would get a booth of its own that stops when the recipe ends.
#
# Every recipe that runs folio uses the demo store in ./.sandbox when there is one
# (scripts/sandbox.sh), else your own store.
#
# Created from `booth just-init`
# (https://github.com/NawaMan/CodingBooth/blob/main/docs/just/Justfile).

booth        := env("BOOTH", "./booth")
own-booth    := if justfile_directory() == "/home/coder/code" { "true" } else if path_exists(justfile_directory() / ".booth") == "true" { "false" } else { "true" }
run-in-booth := if env("BOOTH_CONTAINER_NAME", "") == "" { booth + " exec --run --" } else if own-booth == "true" { "" } else { "echo 'just: " + file_name(justfile_directory()) + " has its own booth, and this is the " + env("BOOTH_CONTAINER_NAME") + " booth - exit it and run the recipe on the host.' >&2; exit 2;" }
run-on-host  := if env("BOOTH_CONTAINER_NAME", "") == "" { "" } else { "echo 'just: this recipe runs on the host - exit the booth and run it there.' >&2; exit 2;" }

[private]
default:
    @just --list --unsorted

# Make a throwaway store in .sandbox/ with fake values (never touches your own store).
demo-store:
    {{run-in-booth}} scripts/demo-store.sh

# Check how the vars files are written (no store needed).
check:
    {{run-in-booth}} folio check vars server.vars test.vars

# Show where each variable would come from: the server, the test, the seed. No value is read.
names:
    {{run-in-booth}} bash -c 'source scripts/sandbox.sh && echo "== server: server.vars" && folio exec -s --names --vars server.vars && echo "== test: test.vars" && folio exec -s --names --vars test.vars && echo "== seed: server.vars + test.vars" && folio exec -s --names --vars server.vars --vars test.vars'

# Make the role, the database, the tables, the test user and its starter TODOs.
seed:
    {{run-in-booth}} bash -c 'source scripts/sandbox.sh && folio exec DB_USER=myapp/db/user -- scripts/db-auth.sh && folio exec -s --vars server.vars --vars test.vars -- python3 seed.py'

# Start the back end on :8080, in the background. The page is at / (the host port: see ./booth's output).
start:
    {{run-in-booth}} scripts/start-server.sh

# The end-to-end test: log in as the test user and walk the TODO API.
test:
    {{run-in-booth}} bash -c 'source scripts/sandbox.sh && folio exec -s --vars test.vars -- python3 e2e_test.py'

# Stop the back end.
stop:
    {{run-in-booth}} scripts/stop-server.sh

# The whole walk-through: the demo store, check, names, seed, start, test.
demo: demo-store check names seed start test

# Stop the server and remove the demo store (.sandbox/) and the log (.tmp/).
clean: stop
    {{run-in-booth}} rm -rf .sandbox .tmp

# Open a shell in this project's booth, starting it if needed.
shell:
    {{run-on-host}} {{booth}} shell --run
