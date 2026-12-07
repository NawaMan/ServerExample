"""The back end — what this project is: a small TODO list, as a JSON API over a Postgres database.
Python's standard library + psycopg.

Run it with what server.vars sets, in the foreground, its log on the screen (just server):

    folio exec -s --use @myapp --vars server.vars -- python3 server.py

The same in prod: only where server.vars's values come from changes. The page that uses it is a
client, somewhere else (in dev, client/).

    GET    /health            {"db": "ok"} when the database answers
    POST   /login             {"user": …, "password": …} -> {"token": …}, or 401
    GET    /me                -> {"user": …}
    GET    /todos             -> [{"id", "title", "done"}, …], your own, oldest first
    POST   /todos             {"title": …} -> the new one, 201
    POST   /todos/<id>/done   -> the TODO, done
    DELETE /todos/<id>        -> 204

Everything but /health and /login needs `Authorization: Bearer <token>`, from /login.

Its configuration is environment variables only, as a twelve-factor app's: it does not know or
care that Folio put them there. It logs each request's method, path and status; with
LOG_LEVEL=debug (dev), also who logged in and what changed. Never a body, a header, a password, a
token, or any value it was given.
"""

import json
import logging
import os
import re
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

import psycopg

from passwords import check_password, make_token, new_salt, read_token

NEEDS = ["PORT", "DB_HOST", "DB_NAME", "DB_USER", "DB_PASSWORD", "PASSWORD_PEPPER", "TOKEN_KEY", "SUPPORT_EMAIL"]
SECRETS = ["DB_PASSWORD", "PASSWORD_PEPPER", "TOKEN_KEY"]
ONE_TODO = re.compile(r"^/todos/(\d+)(/done)?$")
NO_USER = (new_salt(), bytes(32))  # the salt and hash an unknown user's login is checked against

missing = [name for name in NEEDS if not os.environ.get(name)]
if missing:
    sys.exit(f"server: missing {', '.join(missing)}. Run it with: folio exec -s --use @myapp --vars server.vars -- python3 server.py")

env = os.environ
logging.basicConfig(level=env.get("LOG_LEVEL", "info").upper(), format="server: %(message)s")
log = logging.getLogger()


def database():
    return psycopg.connect(
        host=env["DB_HOST"], dbname=env["DB_NAME"], user=env["DB_USER"], password=env["DB_PASSWORD"], connect_timeout=3
    )


def todo(row):
    return {"id": row[0], "title": row[1], "done": row[2]}


class Api(BaseHTTPRequestHandler):
    # --- replies ---

    def reply(self, status, body=None):
        data = b"" if body is None else json.dumps(body).encode()
        self.send_response(status)
        if body is not None:
            self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt, *args):  # the method, path and status only
        log.info("%s %s -> %s", self.command, self.route, args[1] if len(args) > 1 else "")

    # --- what a request carries ---

    @property
    def route(self):
        """The path, without its query string: /todos?x=1 is /todos. (Not logged: it can hold a value.)"""
        return urlsplit(getattr(self, "path", "") or "").path

    def user(self):
        """The user the request's token was made for, or None (then it has replied 401)."""
        auth = self.headers.get("Authorization", "")
        user = read_token(auth.removeprefix("Bearer "), env["TOKEN_KEY"]) if auth.startswith("Bearer ") else None
        if not user:
            self.reply(401, {"error": "no valid token: log in first"})
        return user

    def body(self):
        """The request's JSON object; a ValueError when it is not one (then reply 400)."""
        length = int(self.headers.get("Content-Length", 0) or 0)
        body = json.loads(self.rfile.read(length) or b"{}")
        if not isinstance(body, dict):
            raise ValueError("not a JSON object")
        return body

    def with_db(self, work):
        """Run work(db) and reply with what it returns. A database that does not answer is a 503;
        a token for a user no longer in the database (say, after just db-reset) a 401; any other
        database error a 500, logged by its kind only (its message can hold a value). A 503 or a 500
        also says whom to ask: SUPPORT_EMAIL."""
        try:
            with database() as db:
                status, body = work(db)
        except psycopg.OperationalError as e:
            # psycopg's message names the problem, never the password.
            status, body = 503, {"db": str(e).strip().splitlines()[-1], "support": env["SUPPORT_EMAIL"]}
        except psycopg.errors.ForeignKeyViolation:
            status, body = 401, {"error": "no such user any more: log in again"}
        except psycopg.Error as e:
            log.error("  database error: %s", type(e).__name__)
            status, body = 500, {"error": "database error", "support": env["SUPPORT_EMAIL"]}
        self.reply(status, body)

    # --- the routes ---

    def do_GET(self):
        if self.route == "/health":

            def health(db):
                db.execute("SELECT 1")
                return 200, {"db": "ok"}

            return self.with_db(health)
        if self.route == "/me":
            user = self.user()
            return user and self.reply(200, {"user": user})
        if self.route == "/todos":
            user = self.user()
            sql = "SELECT id, title, done FROM todos WHERE owner = %s ORDER BY id"
            return user and self.with_db(lambda db: (200, [todo(r) for r in db.execute(sql, (user,))]))
        self.reply(404, {"error": "not found"})

    def do_POST(self):
        if self.route == "/login":
            return self.login()
        if self.route == "/todos":
            user = self.user()
            if not user:
                return
            try:
                title = str(self.body()["title"]).strip()
            except (ValueError, KeyError):
                title = ""
            if not title:
                return self.reply(400, {"error": 'send {"title": …}'})
            sql = "INSERT INTO todos (owner, title) VALUES (%s, %s) RETURNING id, title, done"

            def add(db):
                added = todo(db.execute(sql, (user, title)).fetchone())
                log.debug("  %s added TODO %s", user, added["id"])
                return 201, added

            return self.with_db(add)
        match = ONE_TODO.match(self.route)
        if match and match[2]:
            user = self.user()
            sql = "UPDATE todos SET done = true WHERE id = %s AND owner = %s RETURNING id, title, done"

            def done(db):
                row = db.execute(sql, (int(match[1]), user)).fetchone()
                return (200, todo(row)) if row else (404, {"error": "no such TODO"})

            return user and self.with_db(done)
        self.reply(404, {"error": "not found"})

    def do_DELETE(self):
        match = ONE_TODO.match(self.route)
        if not match or match[2]:
            return self.reply(404, {"error": "not found"})
        user = self.user()
        sql = "DELETE FROM todos WHERE id = %s AND owner = %s"

        def delete(db):
            gone = db.execute(sql, (int(match[1]), user)).rowcount
            return (204, None) if gone else (404, {"error": "no such TODO"})

        return user and self.with_db(delete)

    def login(self):
        try:
            body = self.body()
            user, password = str(body["user"]), str(body["password"])
        except (ValueError, KeyError):
            return self.reply(400, {"error": 'send {"user": …, "password": …}'})

        def check(db):
            row = db.execute("SELECT salt, hash FROM users WHERE name = %s", (user,)).fetchone()
            # An unknown user is hashed too, against a stand-in, so that it takes as long as a wrong
            # password: how long a refusal takes does not tell who has an account.
            salt, stored = (bytes(row[0]), bytes(row[1])) if row else NO_USER
            matches = check_password(password, salt, stored, env["PASSWORD_PEPPER"])
            if not row or not matches:
                log.debug("  login refused for %r", user)
                return 401, {"error": "bad user or password"}
            log.debug("  %s logged in (a token, not shown)", user)
            return 200, {"token": make_token(user, env["TOKEN_KEY"])}

        self.with_db(check)


log.info("database %s as %s at %s", env["DB_NAME"], env["DB_USER"], env["DB_HOST"])
log.info("secrets: %s — given (not shown)", ", ".join(SECRETS))
log.info("log level %s; listening on :%s — Ctrl-C stops it", logging.getLevelName(log.getEffectiveLevel()).lower(), env["PORT"])
try:
    ThreadingHTTPServer(("0.0.0.0", int(env["PORT"])), Api).serve_forever()
except KeyboardInterrupt:
    log.info("stopped")
