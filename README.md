# ServerExample

A small TODO app — a JSON API over a Postgres dev/test database, and a web page — that takes its
configuration from **environment variables**, with **[Folio](https://github.com/NawaMan/EnvFolio)**
handing them over instead of a `.env` file.

- **Two vars files, committed.** `server.vars` lists what the server needs, `test.vars` what the
  end-to-end test needs, each by its own names, with no value in them. The seed takes both.
- **The values stay in your Folio store** — the database password, the password *pepper*, the
  token key and the dev/test login encrypted, the rest signed — and each process gets only what
  its files name. The test never sees the database password; the server never sees the test
  user's password.
- **It runs in a [CodingBooth](https://codingbooth.io)**, with Python, Postgres and Folio
  already in it. On the host you need only Docker.
- **A throwaway demo store** with fake values, so trying it never touches your own store.

## Try it

```bash
./booth            # open the booth (the first time builds it: a few minutes)
just demo          # inside: the demo store, check, names, seed, start, test
```

Then open the page — the host port is the one `./booth` printed for 8080 — and log in as
`alice`, password `hunter2` (the demo store's fake one).

Or one step at a time, inside the booth:

```bash
just demo-store    # a throwaway store in .sandbox/, fake values
just check         # folio check vars: how the files are written, no store needed
just names         # folio exec --names: where each variable would come from, no value read
just seed          # the role, the database, the tables, the test user and its starter TODOs
just start         # the server, on :8080: the API and the page
just test          # the end-to-end test: log in as the test user, walk the TODO API
just stop          # stop the server
just clean         # stop it and remove .sandbox/ and .tmp/
```

What `just test` prints:

```
test: ✅ log in as alice (a token, not shown)
test: ✅ a wrong password is refused (401)
test: ✅ no token, no TODOs (401)
test: ✅ GET /me says alice
test: ✅ add “e2e test, 10:49:18”
test: ✅ it is in the list (4 TODOs)
test: ✅ tick it off
test: ✅ remove it
test: all passed
```

## The vars files

```bash
# server.vars
LOG_LEVEL=info
PORT=8080
DB_HOST=${DB_HOST:-@{myapp/db/host}}
DB_NAME=@{myapp/db/name}
DB_USER=@{myapp/db/user}
DB_PASSWORD=@{myapp/db/password}
PASSWORD_PEPPER=@{myapp/auth/pepper}
TOKEN_KEY=@{myapp/auth/token-key}
```

```bash
# test.vars
API_URL=${API_URL:-http://localhost:8080}
TEST_USER=@{myapp/test-user/name}
TEST_PASSWORD=@{myapp/test-user/password}
```

Each process runs with its file, or both:

```bash
folio exec -s --vars server.vars                  -- python3 server.py     # the server
folio exec -s --vars test.vars                    -- python3 e2e_test.py   # the test
folio exec -s --vars server.vars --vars test.vars -- python3 seed.py       # the seed
```

`-s` (`--secrets`) is needed because the files name secrets; without it, Folio refuses. The seed
gets both files: the database and the pepper to make the tables and hash the test user's
password, and the test user to make. Nothing is written twice.

| Variable          | Server | Test | Seed | From the store             | Kind                              |
| ----------------- | :----: | :--: | :--: | -------------------------- | --------------------------------- |
| `LOG_LEVEL`       |   ✓    |      |  ·   | — (`info`)                 | a constant                        |
| `PORT`            |   ✓    |      |  ·   | — (`8080`)                 | a constant                        |
| `DB_HOST`         |   ✓    |      |  ✓   | `myapp/db/host`            | 📄 text — yours wins when set     |
| `DB_NAME`         |   ✓    |      |  ✓   | `myapp/db/name`            | 📄 text                           |
| `DB_USER`         |   ✓    |      |  ✓   | `myapp/db/user`            | 📄 text                           |
| `DB_PASSWORD`     |   ✓    |      |  ✓   | `myapp/db/password`        | 🔑 secret                         |
| `PASSWORD_PEPPER` |   ✓    |      |  ✓   | `myapp/auth/pepper`        | 🔑 secret                         |
| `TOKEN_KEY`       |   ✓    |      |  ·   | `myapp/auth/token-key`     | 🔑 secret                         |
| `API_URL`         |        |  ✓   |  ·   | — (`http://localhost:8080`) | a constant — yours wins when set |
| `TEST_USER`       |        |  ✓   |  ✓   | `myapp/test-user/name`     | 📄 text                           |
| `TEST_PASSWORD`   |        |  ✓   |  ✓   | `myapp/test-user/password` | 🔑 secret                         |

(· — given to the seed, which does not use it.)

The server itself knows nothing of Folio: it reads environment variables, as any app does
(`server.py`). Folio is only how they get there.

## The app

| Request                  | What it does                                   |
| ------------------------ | ---------------------------------------------- |
| `GET /`                  | the web page (`www/index.html`)                |
| `GET /health`            | `{"db": "ok"}` when the database answers       |
| `POST /login`            | `{"user", "password"}` → `{"token"}`, or 401   |
| `GET /me`                | who the token is for                           |
| `GET /todos`             | your TODOs                                     |
| `POST /todos`            | `{"title"}` → the new one                      |
| `POST /todos/<id>/done`  | tick one off                                   |
| `DELETE /todos/<id>`     | remove one                                     |

All but the first three need `Authorization: Bearer <token>`. The server logs each request's
method, path and status — never a body, a header or a value.

**The dev/test password has two users.** A person types it into the page. The end-to-end test
(`e2e_test.py`) gets it from Folio: it logs in by itself, with no one typing and no password in
its code — in CI, say.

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

The database password is real too: `scripts/db-auth.sh` makes the booth's Postgres ask the app's
role for it (the booth trusts local connections otherwise). Without it:

```
psql: error: … failed: fe_sendauth: no password supplied
```

## Your environment first

`DB_HOST` and `API_URL` take your environment's value when it is set:
`DB_HOST=${DB_HOST:-@{myapp/db/host}}`. Point the server at another database for one run:

```bash
DB_HOST=db.test.internal folio exec -s --vars server.vars -- python3 server.py
```

`just names` shows which one would be used (`[$DB_HOST]` or `[myapp/db/host(T)]`). From Folio
2.3.0 (not released yet; see its CHANGELOG), the same line can be written
`DB_HOST=@{=myapp/db/host}` — the variable the item is named by, when it is set, else the item.
This example keeps the long form, which every Folio version reads.

## With your own store

`just clean` removes the demo store; from then on the recipes use your own. Insert the same
names, with your own values:

```bash
folio insert text   -t localhost myapp/db/host
folio insert text   -t myapp_dev myapp/db/name
folio insert text   -t app       myapp/db/user
folio insert secret              myapp/db/password
folio insert secret              myapp/auth/pepper
folio insert secret              myapp/auth/token-key
folio insert text   -t alice     myapp/test-user/name
folio insert secret              myapp/test-user/password
```

Inside the booth, Folio's store lives in the container unless the booth is set up otherwise; see
CodingBooth's `envfolio` setup for keeping it, or for using the host's store.

## Files

| Path | What it is |
| ---- | ---------- |
| `server.vars`, `test.vars` | what each process needs, and where from — committed |
| `server.py` | the back end: the API and the page |
| `www/index.html` | the front end: log in, see, add, tick off and remove TODOs |
| `e2e_test.py` | the end-to-end test, with the dev/test login |
| `seed.py` | the role, the database, the tables, the test user, its starter TODOs |
| `passwords.py` | the salt, the pepper and the tokens |
| `scripts/demo-store.sh` | the throwaway store in `.sandbox/` (fake values) |
| `scripts/db-auth.sh` | make Postgres ask the app's role for its password |
| `scripts/start-server.sh`, `stop-server.sh` | the server in the background, its log in `.tmp/` |
| `.booth/` | the CodingBooth: Python, `psycopg` (`.booth/requirements.txt`), Postgres |

Nothing here is a production setup: one booth, a dev/test database, fake demo values.
