"""Server-side sessions for individually authenticated Oracle connections."""

from contextlib import contextmanager
from dataclasses import dataclass, field
from hashlib import sha256
import secrets
from threading import Lock, RLock
from time import monotonic

import oracledb


@dataclass
class LoginSession:
    connection: object
    csrf_token: str
    expires_at: float
    lock: RLock = field(default_factory=RLock)
    closed: bool = False


def close_connection(connection):
    try:
        connection.close()
    except oracledb.Error:
        # A disconnected Oracle session is already unusable.
        pass


class LoginSessions:
    def __init__(self, lifetime=900, capacity=32, clock=monotonic):
        self.lifetime = lifetime
        self.capacity = capacity
        self.clock = clock
        self.entries = {}
        self.lock = Lock()

    @staticmethod
    def key(token):
        if not token or len(token) != 43:
            return None
        return sha256(token.encode()).digest()

    @staticmethod
    def close(entry):
        with entry.lock:
            if not entry.closed:
                entry.closed = True
                close_connection(entry.connection)

    def reap(self):
        now = self.clock()
        with self.lock:
            expired_keys = [key for key, entry in self.entries.items() if entry.expires_at <= now]
            expired = [self.entries.pop(key) for key in expired_keys]
        for entry in expired:
            self.close(entry)

    def create(self, connection):
        self.reap()
        token = secrets.token_urlsafe(32)
        with self.lock:
            if len(self.entries) >= self.capacity:
                return None
            self.entries[self.key(token)] = LoginSession(
                connection, secrets.token_urlsafe(32), self.clock() + self.lifetime
            )
        return token

    @contextmanager
    def borrow(self, token):
        with self.lock:
            entry = self.entries.get(self.key(token))
        if entry is None:
            yield None
            return
        with entry.lock:
            if entry.closed or entry.expires_at <= self.clock():
                yield None
            else:
                yield entry

    def revoke(self, token):
        with self.lock:
            entry = self.entries.pop(self.key(token), None)
        if entry is not None:
            self.close(entry)
