"""Password hashing and login tokens, shared by the server and the seed.

A password is never stored. The database keeps, for each user, a random SALT and a HASH:

    hash = PBKDF2-SHA256( HMAC-SHA256(PEPPER, password), salt, 200 000 rounds )

- The SALT is per user and sits in the database next to the hash. It is not a secret: it makes two
  equal passwords hash differently, and makes precomputed tables useless.
- The PEPPER is one secret for the whole server, mixed into every hash and kept OUT of the
  database (here it comes from Folio, as PASSWORD_PEPPER). A stolen copy of the database alone is
  then not enough to try guesses against the hashes.

A login token is `<user>.<expiry>` signed with TOKEN_KEY (HMAC-SHA256), so the server can check it
without storing it. Python's standard library only.
"""

import base64
import hashlib
import hmac
import os
import time

ROUNDS = 200_000
TOKEN_SECONDS = 15 * 60


def new_salt() -> bytes:
    return os.urandom(16)


def hash_password(password: str, salt: bytes, pepper: str) -> bytes:
    peppered = hmac.new(pepper.encode(), password.encode(), hashlib.sha256).digest()
    return hashlib.pbkdf2_hmac("sha256", peppered, salt, ROUNDS)


def check_password(password: str, salt: bytes, stored: bytes, pepper: str) -> bool:
    return hmac.compare_digest(hash_password(password, salt, pepper), stored)


def _b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def _unb64(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def make_token(user: str, key: str) -> str:
    payload = f"{user}.{int(time.time()) + TOKEN_SECONDS}".encode()
    sig = hmac.new(key.encode(), payload, hashlib.sha256).digest()
    return f"{_b64(payload)}.{_b64(sig)}"


def read_token(token: str, key: str) -> str | None:
    """The user a token was made for, or None when it is forged, broken or expired."""
    try:
        payload_b64, sig_b64 = token.split(".")
        payload = _unb64(payload_b64)
        good = hmac.new(key.encode(), payload, hashlib.sha256).digest()
        if not hmac.compare_digest(good, _unb64(sig_b64)):
            return None
        user, expiry = payload.decode().rsplit(".", 1)
        return user if int(expiry) > time.time() else None
    except ValueError:
        return None
