"""Seed the dev database: the app's role and database, its tables, and the test user. Dev only.

Run it with what server.vars and test-client.vars set (just db-start, just db-reset):

    folio exec -s --use @myapp --vars server.vars --vars test-client.vars -- python3 seed.py [--reset]

As the booth's own Postgres superuser (your user, over the local socket), it makes the role
DB_USER with the password DB_PASSWORD, and the database DB_NAME it owns. Then, as that role and
with that password, it makes the tables and puts in TEST_USER, its password hashed with a new salt
and PASSWORD_PEPPER (passwords.py), and a few TODOs to start with. Safe to run again: it keeps
what is there, and adds the starter TODOs only to a user who has none.

--reset drops the database first: back to the save point — empty, then seeded.

It prints what it did, never a value.
"""

import os
import sys

import psycopg
from psycopg import sql

from passwords import hash_password, new_salt

NEEDS = ["DB_HOST", "DB_NAME", "DB_USER", "DB_PASSWORD", "PASSWORD_PEPPER", "TEST_USER", "TEST_PASSWORD"]
missing = [name for name in NEEDS if not os.environ.get(name)]
if missing:
    sys.exit(
        f"seed: missing {', '.join(missing)}. Run it with:"
        " folio exec -s --use @myapp --vars server.vars --vars test-client.vars -- python3 seed.py"
    )
reset = sys.argv[1:] == ["--reset"]

STARTERS = ["Try folio exec", "Commit server.vars, not .env", "Keep the values out of plain sight"]

env = os.environ
role, dbname, user = env["DB_USER"], env["DB_NAME"], env["TEST_USER"]

# As the superuser, over the local socket (the booth trusts it): the role and its database.
with psycopg.connect(dbname="postgres", autocommit=True) as admin:
    exists = admin.execute("SELECT 1 FROM pg_roles WHERE rolname = %s", (role,)).fetchone()
    verb = "ALTER" if exists else "CREATE"
    admin.execute(
        sql.SQL(verb + " ROLE {} LOGIN PASSWORD {}").format(sql.Identifier(role), sql.Literal(env["DB_PASSWORD"]))
    )
    print(f"seed: role {role} ✅ (its password set)")
    if reset:
        # WITH (FORCE): a running server's connections are closed too (Postgres 13+).
        admin.execute(sql.SQL("DROP DATABASE IF EXISTS {} WITH (FORCE)").format(sql.Identifier(dbname)))
        print(f"seed: database {dbname} dropped — back to empty")
    if not admin.execute("SELECT 1 FROM pg_database WHERE datname = %s", (dbname,)).fetchone():
        admin.execute(sql.SQL("CREATE DATABASE {} OWNER {}").format(sql.Identifier(dbname), sql.Identifier(role)))
    print(f"seed: database {dbname} ✅")

# As the app's role, with its password, over TCP — as the server will connect.
with psycopg.connect(host=env["DB_HOST"], dbname=dbname, user=role, password=env["DB_PASSWORD"]) as db:
    db.execute(
        """CREATE TABLE IF NOT EXISTS users (
               name text PRIMARY KEY,
               salt bytea NOT NULL,
               hash bytea NOT NULL)"""
    )
    db.execute(
        """CREATE TABLE IF NOT EXISTS todos (
               id      serial PRIMARY KEY,
               owner   text NOT NULL REFERENCES users (name) ON DELETE CASCADE,
               title   text NOT NULL,
               done    boolean NOT NULL DEFAULT false,
               created timestamptz NOT NULL DEFAULT now())"""
    )
    salt = new_salt()
    db.execute(
        """INSERT INTO users (name, salt, hash) VALUES (%s, %s, %s)
           ON CONFLICT (name) DO UPDATE SET salt = EXCLUDED.salt, hash = EXCLUDED.hash""",
        (user, salt, hash_password(env["TEST_PASSWORD"], salt, env["PASSWORD_PEPPER"])),
    )
    print(f"seed: tables users, todos ✅; test user {user} ✅ (a salt and a peppered hash, no password)")
    if not db.execute("SELECT 1 FROM todos WHERE owner = %s", (user,)).fetchone():
        for title in STARTERS:
            db.execute("INSERT INTO todos (owner, title) VALUES (%s, %s)", (user, title))
        print(f"seed: {len(STARTERS)} TODOs for {user} to start with ✅")
