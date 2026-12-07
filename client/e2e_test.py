"""The end-to-end test: log in as the dev/test user, as the web page would, and walk the TODO API.

Run it with what test-client.vars sets (just test), against a running server (just server):

    folio exec -s --use @myapp --vars test-client.vars -- python3 client/e2e_test.py

This is where a dev/test password belongs in Folio: a test that logs in by itself, with no one
typing it and no password in the test's code. It gets the server's address and the test login,
and nothing else: not the database, not the pepper, not the token key. It never prints the
password or the token, and removes the TODO it adds.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.request

NEEDS = ["API_URL", "TEST_USER", "TEST_PASSWORD"]
missing = [name for name in NEEDS if not os.environ.get(name)]
if missing:
    sys.exit(f"test: missing {', '.join(missing)}. Run it with: folio exec -s --use @myapp --vars test-client.vars -- python3 client/e2e_test.py")

api = os.environ["API_URL"].rstrip("/")
user = os.environ["TEST_USER"]
failed = 0


def call(method, path, body=None, token=None):
    request = urllib.request.Request(api + path, method=method)
    if body is not None:
        request.data = json.dumps(body).encode()
        request.add_header("Content-Type", "application/json")
    if token:
        request.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            data = response.read()
            return response.status, json.loads(data) if data else None
    except urllib.error.HTTPError as e:
        data = e.read()
        return e.code, json.loads(data) if data else None
    except urllib.error.URLError as e:
        sys.exit(f"test: cannot reach {api}: {e.reason}. Is the server up? (just server, in another shell)")


def check(what, ok):
    global failed
    print(f"test: {'✅' if ok else '❌'} {what}")
    failed += not ok


# Logging in: the right password gives a token, a wrong one does not.
status, body = call("POST", "/login", {"user": user, "password": os.environ["TEST_PASSWORD"]})
check(f"log in as {user} (a token, not shown)", status == 200 and "token" in body)
if status != 200:
    sys.exit(f"test: cannot go on without a login: {status} {body}")
token = body["token"]
status, _ = call("POST", "/login", {"user": user, "password": "not-the-password"})
check("a wrong password is refused (401)", status == 401)
status, _ = call("GET", "/todos")
check("no token, no TODOs (401)", status == 401)

# The TODOs: add one, see it, tick it off, remove it.
status, me = call("GET", "/me", token=token)
check(f"GET /me says {user}", status == 200 and me == {"user": user})
title = f"e2e test, {time.strftime('%H:%M:%S')}"
status, added = call("POST", "/todos", {"title": title}, token=token)
check(f"add “{title}”", status == 201 and added["title"] == title and not added["done"])
status, todos = call("GET", "/todos", token=token)
check(f"it is in the list ({len(todos)} TODOs)", status == 200 and added in todos)
status, done = call("POST", f"/todos/{added['id']}/done", token=token)
check("tick it off", status == 200 and done["done"])
status, _ = call("DELETE", f"/todos/{added['id']}", token=token)
status_after, todos = call("GET", "/todos", token=token)
check("remove it", status == 204 and all(t["id"] != added["id"] for t in todos))

print(f"test: {'all passed' if not failed else f'{failed} failed'}")
sys.exit(1 if failed else 0)
