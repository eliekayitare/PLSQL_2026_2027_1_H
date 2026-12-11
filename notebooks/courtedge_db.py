"""CourtEdge - shared helpers for the notebooks.

Connects to the local Oracle XE database (service XEPDB1) with python-oracledb
in thin mode (no Oracle client needed). Passwords (and the Groq API key) are
read from the .env file in the project root (see .env.example) or asked for
once. They are never written into a notebook or a file.
"""
import getpass
import os
from pathlib import Path

import oracledb
import pandas as pd
from dotenv import load_dotenv

# .env is in the project root, one folder above notebooks/. It is git-ignored.
load_dotenv(Path(__file__).resolve().parent.parent / ".env")

DSN = os.environ.get("COURTEDGE_DSN", "localhost:1521/XEPDB1")
_passwords = {}


def connect(user="COURTEDGE"):
    """Open a connection. The password comes from the environment variable
    <USER>_PASSWORD (e.g. COURTEDGE_PASSWORD) or is asked for once."""
    user = user.upper()
    if user not in _passwords:
        _passwords[user] = os.environ.get(f"{user}_PASSWORD") or getpass.getpass(
            f"Password for {user}: "
        )
    return oracledb.connect(user=user, password=_passwords[user], dsn=DSN)


def query(conn, sql, params=None):
    """Run a SELECT and return a pandas DataFrame with lower-case column names."""
    with conn.cursor() as cur:
        cur.execute(sql, params or {})
        cols = [d[0].lower() for d in cur.description]
        return pd.DataFrame(cur.fetchall(), columns=cols)
