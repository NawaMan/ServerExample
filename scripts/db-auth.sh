#!/usr/bin/env bash
# db-auth.sh — make the booth's Postgres ask DB_USER for its password.
#
# The booth's Postgres trusts every local connection (a dev default), which would make
# DB_PASSWORD decoration. This puts a scram-sha-256 rule for DB_USER over TCP first in
# pg_hba.conf, and reloads. The booth writes its own pg_hba.conf at every start, so the seed and
# the server run this each time; it is safe to run again. Your own superuser, over the local
# socket, is still trusted: that is how seed.py makes the role.
set -euo pipefail

: "${DB_USER:?db-auth: DB_USER is not set (run it under folio exec --vars)}"

hba=$(psql -d postgres -tAc 'SHOW hba_file')
rule="host all $DB_USER all scram-sha-256"
if ! sudo -u postgres grep -qxF "$rule" "$hba"; then
    sudo -u postgres sh -c "{ printf '# ServerExample: %s logs in with its password\n%s\n' '$DB_USER' '$rule'; cat '$hba'; } > '$hba.new' && mv '$hba.new' '$hba'"
    psql -d postgres -qtAc 'SELECT pg_reload_conf()' > /dev/null
fi
echo "db-auth: $DB_USER needs its password over TCP ✅"
