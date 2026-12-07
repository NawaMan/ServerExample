# ServerExample

A back end — a small TODO API over Postgres — whose configuration comes from **environment
variables**, handed over by **[Folio](https://github.com/NawaMan/EnvFolio)** instead of a `.env`
file, and developed in a **[CodingBooth](https://codingbooth.io)**.

## The story

- **This project is the back end** (`server.py`). In prod its database is elsewhere, and so are
  its clients: the server finds them through its environment variables.
- **In dev, the booth stands in for both:** a dev database (the booth's own Postgres) and an
  example client (`client/`: the TODO page, and an end-to-end test).
- **`server.vars` is the same in dev and prod.** It names what the server needs and where each
  value comes from — never a value — so it is committed with the code. Only where the values come
  from changes: your store in dev; another store, or a `.folio` file, in prod.
- **`test-client.vars` is dev only:** the example client's address for the server, and the
  dev/test login. Prod has no test user.

## Try it

You need Docker and [just](https://just.systems) on the host; the rest is in the booth.

> **Until Folio 2.3.0 is released**, the vars files need `@{=…}`, which the booth's Folio 2.2.0
> does not read. Copy `folio` from EnvFolio's `main` branch to `.folio-dev/folio` (gitignored),
> on the host; the recipes put it first on the PATH (`scripts/sandbox.sh`):
>
> ```bash
> mkdir -p .folio-dev && cp ../EnvFolio/folio .folio-dev/folio
> ```

```bash
./booth              # shell 1: open the booth (the first time builds it: a few minutes)
just booth           #   what is in it, and where on your host
just setup           #   a throwaway Folio store in .sandbox/, fake values
just db-start        #   the dev database, seeded
just server          #   the server, in dev mode: its log stays on this screen
```

```bash
./booth              # shell 2, from the host: a second shell in the same booth
just client-start    #   the example client: open the page it prints, log in as alice / hunter2
just test            #   the end-to-end test — watch shell 1's log
```

`just` lists every lesson. Each says what it shows, prints every command before it runs it, and
ends with what to notice:

| Chapter             | Lessons |
| ------------------- | ------- |
| 1 · start           | `booth` — what runs where · `setup` — a throwaway store in `.sandbox/` |
| 2 · dev database    | `db-start` — start it, keep what is in it · `db-reset` — back to the save point: empty, then seeded · `db-status` · `db-stop` |
| 3 · server          | `server` — dev mode, in the foreground, its log on screen; Ctrl-C stops it |
| 4 · example client  | `client-start` / `client-stop` — the TODO page, on :8081 · `test` — the end-to-end test |
| 5 · look            | `store` — names, a text, a secret's metadata, never its value · `vars` · `check` — how the files are written, no store needed · `names` — where each variable would come from, no value read |
| 6 · try             | `no-secrets` — without `-s`, refused · `typo` — stopped at file:line · `env-first` — your `DB_HOST` / `API_URL` for one run · `elsewhere` — run with no store and no keyring, from one exported file · `own-store` |
| 7 · tidy            | `demo` — all of it at once, the server in the background (for CI) · `clean` · `shell` |

## The vars files

```bash
# server.vars — the same in dev and prod
LOG_LEVEL=${LOG_LEVEL:-info}
PORT=8080
@{=db/*}
PASSWORD_PEPPER=@{auth/pepper}
TOKEN_KEY=@{auth/token-key}
SUPPORT_EMAIL=@{company/support-email}
```

```bash
# test-client.vars — dev only
API_URL=${API_URL:-http://localhost:8080}
CLIENT_PORT=8081
TEST_USER=@{test-user/name}
TEST_PASSWORD=@{test-user/password}
```

Who runs with what:

```bash
folio exec -s --use @myapp --vars server.vars                         -- python3 server.py           # the server
folio exec -s --use @myapp --vars test-client.vars                    -- python3 client/client.py    # the example client
folio exec -s --use @myapp --vars test-client.vars                    -- python3 client/e2e_test.py  # the test
folio exec -s --use @myapp --vars server.vars --vars test-client.vars -- python3 seed.py            # the dev database's seed
```

`--use @myapp` says where this project's items are in the store; the files do not (see below).
`-s` (`--secrets`) is needed because the files name secrets; without it, Folio stops. The seed
takes both files: the database and the pepper to make the tables and hash the test user's
password, and the test user to make.

| Variable          | Server | Client & test | Seed | From the store              | Kind                              |
| ----------------- | :----: | :-----------: | :--: | --------------------------- | --------------------------------- |
| `LOG_LEVEL`       |   ✓    |               |  ·   | — (`info`)                  | a constant — yours wins when set  |
| `PORT`            |   ✓    |               |  ·   | — (`8080`)                  | a constant                        |
| `DB_HOST`         |   ✓    |               |  ✓   | `@myapp/db/host`            | 📄 text — yours wins when set     |
| `DB_NAME`         |   ✓    |               |  ✓   | `@myapp/db/name`            | 📄 text — yours wins when set     |
| `DB_USER`         |   ✓    |               |  ✓   | `@myapp/db/user`            | 📄 text — yours wins when set     |
| `DB_PASSWORD`     |   ✓    |               |  ✓   | `@myapp/db/password`        | 🔑 secret — yours wins when set   |
| `PASSWORD_PEPPER` |   ✓    |               |  ✓   | `@myapp/auth/pepper`        | 🔑 secret                         |
| `TOKEN_KEY`       |   ✓    |               |  ·   | `@myapp/auth/token-key`     | 🔑 secret                         |
| `SUPPORT_EMAIL`   |   ✓    |               |  ·   | `company/support-email`     | 📄 text — outside `@myapp`        |
| `API_URL`         |        |       ✓       |  ·   | — (`http://localhost:8080`) | a constant — yours wins when set  |
| `CLIENT_PORT`     |        |       ✓       |  ·   | — (`8081`)                  | a constant                        |
| `TEST_USER`       |        |       ✓       |  ✓   | `@myapp/test-user/name`     | 📄 text                           |
| `TEST_PASSWORD`   |        |       ✓       |  ✓   | `@myapp/test-user/password` | 🔑 secret                         |

In the store, this project's items are in a namespace, `@myapp`: a folder at the front whose name
starts with `@`, which keeps them apart from your other projects'. The vars files do not name it:
they say `@{db/host}`, and whoever runs them picks the namespace with `--use @myapp`, which reads
`@myapp/db/host` for it. So the same files work with another namespace, or with a store or a
`.folio` file that has none. `company/support-email` is outside it: it is the same for all your
projects, so there is one of it, and `--use` leaves it as it is. (`--use` is experimental in
Folio: it may change.)

(· — given to the seed, which does not use it.)

The server knows nothing of Folio: it reads environment variables, as any app does. Folio is only
how they get there.

## The server

| Request                  | What it does                                   |
| ------------------------ | ---------------------------------------------- |
| `GET /health`            | `{"db": "ok"}` when the database answers       |
| `POST /login`            | `{"user", "password"}` → `{"token"}`, or 401   |
| `GET /me`                | who the token is for                           |
| `GET /todos`             | your TODOs                                     |
| `POST /todos`            | `{"title"}` → the new one                      |
| `POST /todos/<id>/done`  | tick one off                                   |
| `DELETE /todos/<id>`     | remove one                                     |

All but the first two need `Authorization: Bearer <token>`. It logs each request's method, path
and status; in dev (`LOG_LEVEL=debug`, as `just server` runs it) also who logged in and what
changed. Never a body, a header, a password, a token or a value.

## The example client (dev only)

`client/client.py` serves the TODO page (`client/index.html`) on :8081 and forwards the page's
`/api/…` calls to the server at `API_URL` — as a front end would, from somewhere else. The browser
talks only to the client, so the server needs no CORS setting. A person types the password into
the page; the client never uses `TEST_PASSWORD`.

**The dev/test password has its real user in the test.** `client/e2e_test.py` logs in by itself,
with the password from Folio: no one types it, and it is not in the test's code — in CI, say.

## Salt, pepper and the token key

A password is never stored. For each user the database keeps a random **salt** and a **hash**
(`passwords.py`):

```
hash = PBKDF2-SHA256( HMAC-SHA256(PEPPER, password), salt, 200 000 rounds )
```

- The **salt** is per user, in the database. It is not a secret: it makes two equal passwords
  hash differently.
- The **pepper** (`PASSWORD_PEPPER`) is one secret for the whole server, mixed into every hash
  and kept *out* of the database, in Folio. A stolen copy of the database alone is not enough.
- The **token key** (`TOKEN_KEY`) signs the login tokens, so the server can check one without
  storing it.

The dev database's password is real too: `scripts/db-auth.sh` makes the booth's Postgres ask the
app's role for it (the booth trusts local connections otherwise).

## Your environment first

`LOG_LEVEL`, `API_URL` and the four `DB_` variables take your environment's value when it is set.
The first two say so the long way, `LOG_LEVEL=${LOG_LEVEL:-info}`. The `DB_` ones come from one
line of `server.vars`, `@{=db/*}` (Folio 2.3.0): for each item under `db/`, the variable it names
when it is set, else the item. `db/host` names `DB_HOST` (`/` as `_`, upper case), so
`@{=db/host}` alone would be `DB_HOST=${DB_HOST:-@{db/host}}`, written once.

Point the server at another database for one run:

```bash
DB_HOST=db.test.internal folio exec -s --use @myapp --vars server.vars -- python3 server.py
```

`just names` shows which one would be used (`[$DB_HOST]` or `db/host(T)`). A secret still
needs `-s`, even when its variable is set. And mind what your shell exports: an
`export DB_HOST=…` left in `~/.bashrc` wins over the store too.

## In prod (later)

The server runs with the same `server.vars`; its values come from somewhere else — a store of its
own on the prod side, or one file exported from it (`folio export -s --use @myapp --vars server.vars -o prod.folio`,
then `folio exec -s --from prod.folio --vars server.vars -- python3 server.py`, with no store and
no `--use` there: the export takes the namespace off. A prod store with no namespace needs no
`--use` either.
`just elsewhere` shows how that works with the test's file). Prod has no test user, and no
`test-client.vars`.

## With your own store

`just clean` removes the demo store; from then on the recipes use your own. Insert the same
names, with your own values (`just own-store` lists them):

```bash
folio insert text   -t localhost @myapp/db/host
folio insert text   -t myapp_dev @myapp/db/name
folio insert text   -t app       @myapp/db/user
folio insert secret              @myapp/db/password
folio insert secret              @myapp/auth/pepper
folio insert secret              @myapp/auth/token-key
folio insert text   -t alice     @myapp/test-user/name
folio insert secret              @myapp/test-user/password
folio insert text   -t you@example.com company/support-email
```

Inside the booth, Folio's store lives in the container unless the booth is set up otherwise; see
CodingBooth's `envfolio` setup for keeping it, or for using the host's store.

## Files

| Path | What it is |
| ---- | ---------- |
| `server.vars` | what the server needs, and where from — dev and prod, committed |
| `test-client.vars` | what the example client and the test need — dev only, committed |
| `server.py` | the back end: the TODO API |
| `passwords.py` | the salt, the pepper and the tokens |
| `seed.py` | the dev database: the role, the tables, the test user, its starter TODOs |
| `client/client.py`, `client/index.html` | the example client: the page, and its calls forwarded to the server |
| `client/e2e_test.py` | the end-to-end test, with the dev/test login |
| `scripts/lessons.sh` | the lessons behind the Justfile |
| `scripts/db.sh` | the dev database: start, reset, status, stop |
| `scripts/db-auth.sh` | make Postgres ask the app's role for its password |
| `scripts/client.sh` | the example client in the background |
| `scripts/demo-store.sh` | the throwaway store in `.sandbox/` (fake values) |
| `scripts/start-server.sh`, `stop-server.sh` | the server in the background, for `just demo` |
| `.booth/` | the CodingBooth: Python, `psycopg`, Postgres, Folio 2.2.0 (`.folio-dev/` until 2.3.0); publishes 8080 and 8081 |

Nothing here is a production setup: one booth, a dev database, fake demo values.
