# sandbox.sh — sourced by the Justfile's recipes: use the demo store in ./.sandbox when there is
# one (scripts/demo-store.sh made it), so trying this example never touches your own store or
# GPG keyring. With no ./.sandbox, nothing changes: folio uses your own store.
#
#     source scripts/sandbox.sh

if [[ -d .sandbox/store ]]; then
    export FOLIO_STORE_DIR="$PWD/.sandbox/store"
    export GNUPGHOME="$PWD/.sandbox/gnupg"
    unset PASSWORD_STORE_DIR
fi
