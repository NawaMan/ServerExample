# sandbox.sh — sourced by the Justfile's recipes: use the demo store in ./.sandbox when there is
# one (scripts/demo-store.sh made it), so trying this example never touches your own store or
# GPG keyring. With no ./.sandbox, nothing changes: folio uses your own store.
#
#     source scripts/sandbox.sh
#
# Until Folio 2.3.0 is released, the vars files need the folio of EnvFolio's main branch (for
# @{=…}): copied to ./.folio-dev/folio (gitignored), it comes first on the PATH. Once the booth
# pins 2.3.0, remove .folio-dev/ and these lines.

if [[ -x .folio-dev/folio && :$PATH: != *":$PWD/.folio-dev:"* ]]; then
    export PATH="$PWD/.folio-dev:$PATH"
fi

if [[ -d .sandbox/store ]]; then
    export FOLIO_STORE_DIR="$PWD/.sandbox/store"
    export GNUPGHOME="$PWD/.sandbox/gnupg"
    unset PASSWORD_STORE_DIR
fi
