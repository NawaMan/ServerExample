"""The example client — dev only: serves the TODO page, and forwards its /api/… calls to the server.

Run it with what test-client.vars sets (just client-start runs it in the background):

    folio exec -s --use @myapp --vars test-client.vars -- python3 client/client.py

    GET  /              the page (client/index.html)
    GET  /client-info   {"api": API_URL, "testUser": TEST_USER} — for the page's dev hint
    *    /api/<path>    forwarded to API_URL/<path>, with its body and its Authorization header

The page talks only to this client, which talks to the server: in prod the client would be
somewhere else, with the server's address its own business. The browser never needs the
server's address, so the server needs no CORS setting.

It never uses TEST_PASSWORD — a person types the password into the page — and never logs a
body, a header or a value: the method, the path and the status.
"""

import json
import os
import sys
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

NEEDS = ["API_URL", "CLIENT_PORT", "TEST_USER"]
missing = [name for name in NEEDS if not os.environ.get(name)]
if missing:
    sys.exit(
        f"client: missing {', '.join(missing)}. Run it with:"
        " folio exec -s --use @myapp --vars test-client.vars -- python3 client/client.py"
    )

env = os.environ
API = env["API_URL"].rstrip("/")
PAGE = Path(__file__).parent / "index.html"


class Client(BaseHTTPRequestHandler):
    def send(self, status, data, content_type="application/json"):
        self.send_response(status)
        if data:
            self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt, *args):  # the method, path and status only
        print(f"client: {self.command} {self.path} -> {args[1] if len(args) > 1 else ''}", flush=True)

    def forward(self):
        length = int(self.headers.get("Content-Length", 0) or 0)
        request = urllib.request.Request(
            API + self.path.removeprefix("/api"),
            data=self.rfile.read(length) if length else None,
            method=self.command,
        )
        for header in ("Authorization", "Content-Type"):
            if self.headers.get(header):
                request.add_header(header, self.headers[header])
        try:
            with urllib.request.urlopen(request, timeout=10) as response:
                return self.send(response.status, response.read())
        except urllib.error.HTTPError as e:
            return self.send(e.code, e.read())
        except urllib.error.URLError:
            body = {"error": f"the server at {API} does not answer: is it running? (just server)"}
            return self.send(502, json.dumps(body).encode())

    def do_GET(self):
        if self.path == "/":
            return self.send(200, PAGE.read_bytes(), "text/html; charset=utf-8")
        if self.path == "/client-info":
            return self.send(200, json.dumps({"api": API, "testUser": env["TEST_USER"]}).encode())
        if self.path.startswith("/api/"):
            return self.forward()
        self.send(404, b'{"error": "not found"}')

    def do_POST(self):
        if self.path.startswith("/api/"):
            return self.forward()
        self.send(404, b'{"error": "not found"}')

    do_DELETE = do_POST


print(f"client: the page on :{env['CLIENT_PORT']}, the API at {API}", flush=True)
ThreadingHTTPServer(("0.0.0.0", int(env["CLIENT_PORT"])), Client).serve_forever()
