import os
from pathlib import Path

import oracledb
import pandas as pd
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent.parent / ".env")

def _setting(name, default=None):
    value = os.getenv(name, default)
    if value is None or value == "":
        if default is None:
            raise RuntimeError(f"{name} is missing from the .env file.")
    return value

DSN = _setting("ORACLE_DSN", "localhost:1521/XE")
OWNER = _setting("ORACLE_USER", "TRAFFIC_APP").upper()
OWNER_PASSWORD = _setting("ORACLE_PASSWORD")
AI_USER = _setting("AI_USER", "AI_READER").upper()
AI_PASSWORD = _setting("AI_PASSWORD")
ORACLE_CLIENT_DIR = os.getenv("ORACLE_CLIENT_DIR") or None
LLM_PROVIDER = _setting("LLM_PROVIDER", "ollama").lower()
OLLAMA_URL = _setting("OLLAMA_URL", "http://localhost:11434/api/generate")
OLLAMA_MODEL = _setting("OLLAMA_MODEL", "llama3.2")
LLM_API_BASE = _setting("LLM_API_BASE", "https://api.groq.com/openai/v1").rstrip("/")
LLM_API_KEY = os.getenv("LLM_API_KEY") or None
LLM_MODEL = _setting("LLM_MODEL", "openai/gpt-oss-120b")
LLM_LABEL = f"{LLM_MODEL} (online)" if LLM_PROVIDER == "api" else f"{OLLAMA_MODEL} (local Ollama)"

_client_ready = False

def _init_client():
    global _client_ready
    if _client_ready or ORACLE_CLIENT_DIR is None:
        return
    oracledb.init_oracle_client(lib_dir=ORACLE_CLIENT_DIR)
    _client_ready = True

def connect(as_ai=False):
    _init_client()
    if as_ai:
        conn = oracledb.connect(user=AI_USER, password=AI_PASSWORD, dsn=DSN)
        with conn.cursor() as cur:
            cur.execute(f"ALTER SESSION SET CURRENT_SCHEMA = {OWNER}")
        return conn
    return oracledb.connect(user=OWNER, password=OWNER_PASSWORD, dsn=DSN)

def read_sql(conn, sql, params=None):
    with conn.cursor() as cur:
        cur.arraysize = 5000
        cur.execute(sql, params or {})
        columns = [d[0].lower() for d in cur.description]
        rows = cur.fetchall()
    return pd.DataFrame(rows, columns=columns)

def enable_output(conn):
    with conn.cursor() as cur:
        cur.callproc("dbms_output.enable", [None])

def print_output(conn):
    with conn.cursor() as cur:
        line = cur.var(str)
        status = cur.var(int)
        while True:
            cur.callproc("dbms_output.get_line", (line, status))
            if status.getvalue() != 0:
                break
            print(line.getvalue() or "")

def scalar(conn, sql, params=None):
    with conn.cursor() as cur:
        cur.execute(sql, params or {})
        return cur.fetchone()[0]
