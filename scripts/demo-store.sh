#!/usr/bin/env bash
# demo-store.sh — make a THROWAWAY Folio store in ./.sandbox with the items this example needs,
# all with obviously fake values, so you can try it without touching your own store or keyring.
#
#     just demo-store          (or: scripts/demo-store.sh)
#     just clean               removes it again
#
# It has its own GPG home (./.sandbox/gnupg) and a demo key with no passphrase: fine for fake
# values, never for real ones. With your own store, insert the same names instead (README).
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/sandbox.sh # for the folio it uses (.folio-dev, until Folio 2.3.0)

SANDBOX=$PWD/.sandbox
if [[ -d $SANDBOX/store ]]; then
    echo "demo-store: $SANDBOX is there already (just clean removes it)."
    exit 0
fi
export FOLIO_STORE_DIR=$SANDBOX/store GNUPGHOME=$SANDBOX/gnupg
unset PASSWORD_STORE_DIR
mkdir -p "$SANDBOX" && mkdir -m 700 "$GNUPGHOME"
[[ $FOLIO_STORE_DIR == "$SANDBOX"/* && $GNUPGHOME == "$SANDBOX"/* ]]

gpg --batch --passphrase '' --quick-generate-key "Demo Key <demo@example.com>" default default never 2>/dev/null
folio init --key demo@example.com < /dev/null > /dev/null

text()   { folio insert text -t "$2" "$1" < /dev/null > /dev/null; }
secret() { printf '%s\n%s\n' "$2" "$2" | folio insert secret "$1" > /dev/null; }

text   @myapp/db/host            localhost
text   @myapp/db/name            myapp_dev
text   @myapp/db/user            app
secret @myapp/db/password        DEMO-db-password-0000
secret @myapp/auth/pepper        DEMO-pepper-0000
secret @myapp/auth/token-key     DEMO-token-key-0000
text   @myapp/test-user/name     alice
secret @myapp/test-user/password hunter2
text   company/support-email     support@example.com   # shared by all your projects: outside @myapp

echo "demo-store: a throwaway store in .sandbox/, with fake values:"
folio ls
