"""Ask the Umuganda database a question in plain words.

    uv run ask.py "Which district had the lowest attendance last month?"

How it stays honest:
  * It connects as UMUGANDA_AI, an account that can only SELECT from the
    analytics views (sql/ai_grants.sql). It cannot change data, and the
    session is also set READ ONLY.
  * The model only writes a query; the query is checked (one SELECT, only
    the granted views, no PL/SQL) before it runs, and its rows are capped.
  * The answer is written from the returned rows alone. No rows -> the
    assistant says the data does not answer the question, without asking
    the model to guess.

The model runs locally with Ollama by default (free). Any OpenAI-compatible
endpoint works too: set AI_BASE_URL, AI_API_KEY and AI_MODEL.
"""

from __future__ import annotations

import json
import os
import re
import sys
from datetime import date, datetime
from decimal import Decimal

import httpx
import oracledb

DSN = os.environ.get("UMUGANDA_DSN", "localhost:1522/FREEPDB1")
AI_USER = os.environ.get("UMUGANDA_AI_USER", "umuganda_ai")
AI_PW = os.environ.get("UMUGANDA_AI_PASSWORD", "umuganda_ai_ro")
OLLAMA_URL = os.environ.get("OLLAMA_URL", "http://localhost:11434")
MODEL = os.environ.get("AI_MODEL", os.environ.get("OLLAMA_MODEL", "qwen2.5-coder:3b"))
MAX_ROWS = 50

FORBIDDEN = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|GRANT|REVOKE|TRUNCATE|BEGIN|DECLARE|EXEC|EXECUTE|CALL"
    r"|COMMIT|ROLLBACK|LOCK|DBMS_\w+|UTL_\w+|SYS\.\w+|FOR\s+UPDATE)\b",
    re.IGNORECASE,
)


class Refused(Exception):
    """The question cannot be answered safely or from the data."""


# --------------------------------------------------------------------- model
def chat(messages: list[dict], temperature: float = 0.0) -> str:
    base = os.environ.get("AI_BASE_URL")
    if base:  # OpenAI-compatible
        r = httpx.post(
            f"{base.rstrip('/')}/chat/completions",
            headers={"Authorization": f"Bearer {os.environ.get('AI_API_KEY', '')}"},
            json={"model": MODEL, "messages": messages, "temperature": temperature},
            timeout=180,
        )
        r.raise_for_status()
        return r.json()["choices"][0]["message"]["content"]
    r = httpx.post(
        f"{OLLAMA_URL}/api/chat",
        json={"model": MODEL, "messages": messages, "stream": False, "options": {"temperature": temperature}},
        timeout=600,
    )
    r.raise_for_status()
    return r.json()["message"]["content"]


# ------------------------------------------------------------------ database
def connect() -> oracledb.Connection:
    conn = oracledb.connect(user=AI_USER, password=AI_PW, dsn=DSN)
    with conn.cursor() as cur:
        cur.execute("ALTER SESSION SET CURRENT_SCHEMA = UMUGANDA")
        cur.execute("SET TRANSACTION READ ONLY")
    return conn


def schema(conn: oracledb.Connection) -> dict[str, list[str]]:
    """The views this account may read, with their columns, from the dictionary."""
    with conn.cursor() as cur:
        cur.execute(
            "SELECT table_name, column_name FROM all_tab_columns "
            "WHERE owner = 'UMUGANDA' ORDER BY table_name, column_id"
        )
        views: dict[str, list[str]] = {}
        for t, c in cur:
            views.setdefault(t, []).append(c)
    return views


VIEW_NOTES = {
    "V_ATTENDANCE_RATE": "AREA_LEVEL is VILLAGE, CELL, SECTOR, DISTRICT or COUNTRY; MONTH is the 1st of the month; "
    "RATE_PCT = 100*ATTENDED/EXPECTED. Filter AREA_LEVEL to the level asked about.",
    "V_MISSED_STREAK": "One row per run of 3+ missed sessions in a row; STILL_MISSING='Y' if the run is ongoing. "
    "To count residents still missing use STILL_MISSING='Y' AND IS_ACTIVE='Y', and filter DISTRICT or SECTOR "
    "when the question names a place.",
    "V_TASK_COMPLETION": "Per district and month: PLANNED_TASKS, COMPLETED, NOT_DONE, COMPLETED_PCT.",
    "V_MATERIAL_USAGE": "Per material across all sessions.",
    "V_MATERIAL_SHORTAGE": "Per district, sector and material where less was allocated than requested. "
    "SESSIONS_SHORT = how many times it was short (use for 'most often'); SHORTFALL = quantity missing.",
    "V_CHALLENGE_HOTSPOTS": "One row per challenge, district and sector. REPORTS counts that place; "
    "to rank challenges nationally use SUM(REPORTS) grouped by CHALLENGE.",
    "V_FORECAST": "Next month's expected attendance per district by two methods (LINEAR, MA3) and the one used.",
    "V_VILLAGE_GEO": "Village -> cell -> sector -> district -> province names.",
}


EXAMPLES = """Q: Which district had the highest attendance rate last month?
SELECT district, rate_pct FROM v_attendance_rate
 WHERE area_level = 'DISTRICT' AND month = (SELECT MAX(month) FROM v_attendance_rate)
 ORDER BY rate_pct DESC FETCH FIRST 1 ROWS ONLY
Q: Which challenges are reported most?
SELECT challenge, SUM(reports) AS reports FROM v_challenge_hotspots GROUP BY challenge ORDER BY 2 DESC
Q: Which sector in Huye was short of materials most often?
SELECT sector, SUM(sessions_short) AS times_short FROM v_material_shortage WHERE district = 'Huye'
 GROUP BY sector ORDER BY 2 DESC FETCH FIRST 1 ROWS ONLY
Q: How did Huye's attendance change month by month?
SELECT month, rate_pct FROM v_attendance_rate WHERE area_level = 'DISTRICT' AND district = 'Huye' ORDER BY month"""


def check_sql(sql: str, allowed: set[str]) -> str:
    sql = sql.strip().strip("`").strip()
    sql = re.sub(r"^sql\s*", "", sql, flags=re.IGNORECASE).rstrip(";").strip()
    if ";" in sql:
        raise Refused("the query had more than one statement")
    if not re.match(r"^(SELECT|WITH)\b", sql, re.IGNORECASE):
        raise Refused("only SELECT queries are allowed")
    if m := FORBIDDEN.search(sql):
        raise Refused(f"the query used {m.group(0).upper()}, which is not allowed")
    ctes = {c.upper() for c in re.findall(r"(\w+)\s+AS\s*\(", sql, re.IGNORECASE)}
    for name in re.findall(r"\b(?:FROM|JOIN)\s+([A-Za-z_][\w$.]*)", sql, re.IGNORECASE):
        base = name.split(".")[-1].upper()
        if base not in allowed and base not in ctes and base != "DUAL":
            raise Refused(f"the query read {name}, which is not one of the shared views")
    return sql


def run(conn: oracledb.Connection, sql: str) -> tuple[list[str], list[tuple]]:
    with conn.cursor() as cur:
        cur.execute(f"SELECT * FROM ({sql}) FETCH FIRST {MAX_ROWS} ROWS ONLY")
        cols = [d[0] for d in cur.description]
        return cols, cur.fetchall()


def plain(v):
    if isinstance(v, (date, datetime)):
        return v.strftime("%Y-%m-%d")
    if isinstance(v, Decimal):
        return float(v)
    return v


# ---------------------------------------------------------------- assistant
def write_sql(question: str, views: dict[str, list[str]], error: str | None, previous: str | None) -> str:
    catalogue = "\n".join(
        f"{v}({', '.join(cols)})" + (f"  -- {VIEW_NOTES[v]}" if v in VIEW_NOTES else "")
        for v, cols in views.items()
    )
    messages = [
        {
            "role": "system",
            "content": "You translate questions about Rwanda's Umuganda community-work attendance into ONE Oracle SQL "
            "SELECT statement. Use only these views and columns:\n"
            f"{catalogue}\n"
            "Rules: return only the SQL, no explanation, no semicolon. Use Oracle syntax (FETCH FIRST n ROWS ONLY, "
            "TRUNC(date,'MM'), ADD_MONTHS). 'Last month' means the latest MONTH in the data: "
            "(SELECT MAX(month) FROM v_attendance_rate). If the question cannot be answered from these views, "
            "return exactly: CANNOT_ANSWER\n"
            f"Examples:\n{EXAMPLES}",
        },
        {"role": "user", "content": question},
    ]
    if error:
        messages += [
            {"role": "assistant", "content": previous or ""},
            {"role": "user", "content": f"That query failed: {error}. Return a corrected query only."},
        ]
    return chat(messages)


def write_answer(question: str, sql: str, cols: list[str], rows: list[tuple]) -> str:
    data = [dict(zip(cols, map(plain, r))) for r in rows]
    return chat(
        [
            {
                "role": "system",
                "content": "Answer the question using ONLY the rows given. Quote numbers exactly as they appear. "
                "Do not add facts, causes or advice that are not in the rows. If the rows do not answer the "
                "question, say so. Two to four sentences, plain words.",
            },
            {
                "role": "user",
                "content": f"Question: {question}\nQuery used: {sql}\n"
                f"Rows ({len(data)}{', capped' if len(data) == MAX_ROWS else ''}):\n"
                f"{json.dumps(data, ensure_ascii=False, default=str)}",
            },
        ]
    )


def ask(question: str, verbose: bool = True) -> dict:
    conn = connect()
    try:
        views = schema(conn)
        allowed = set(views)
        sql, error = None, None
        for _attempt in range(3):
            raw = write_sql(question, views, error, sql)
            if "CANNOT_ANSWER" in raw.upper():
                raise Refused("the shared views do not hold that information")
            sql = check_sql(raw, allowed)
            try:
                cols, rows = run(conn, sql)
                break
            except oracledb.DatabaseError as e:
                error = str(e).splitlines()[0]
        else:
            raise Refused(f"no working query could be written ({error})")
        if not rows:
            answer = "The data has no rows for that question, so there is nothing to report."
        else:
            answer = write_answer(question, sql, cols, rows)
        if verbose:
            print(f"\nQ: {question}\n\n{answer}\n\n-- query ({len(rows)} rows)\n{sql}\n")
        return {"question": question, "sql": sql, "rows": len(rows), "answer": answer}
    except Refused as e:
        msg = f"I can't answer that: {e}."
        if verbose:
            print(f"\nQ: {question}\n\n{msg}\n")
        return {"question": question, "sql": None, "rows": 0, "answer": msg}
    finally:
        conn.close()


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    ask(" ".join(sys.argv[1:]))
