"""
ask.py - "Ask your system": answers questions in plain words using ONLY the RTS-IMDS data.

How it works:
  1. The AI writes one SQL SELECT from the question (it only sees view and column names).
  2. Python checks the SQL: one SELECT, only v_ai_* views, no data-changing keywords.
  3. Oracle runs it as AI_READER (SELECT on v_ai_* views only) in a READ ONLY transaction.
  4. The AI writes the answer from the returned rows only. No rows = "I don't have that data".

AI engine: Groq free tier if GROQ_API_KEY is set on this PC (model picked automatically),
otherwise local Ollama.
"""
import os
import re
import requests
import oracledb
import pandas as pd

# ---------- AI engine settings ----------
GROQ_KEY = os.environ.get("GROQ_API_KEY")
GROQ_URL = "https://api.groq.com/openai/v1/chat/completions"
GROQ_MODELS_URL = "https://api.groq.com/openai/v1/models"
# Preferred models, best first. The first one your Groq account offers is used.
GROQ_PREFERRED = ["llama-3.3-70b-versatile", "openai/gpt-oss-120b", "openai/gpt-oss-20b",
                  "meta-llama/llama-4-maverick-17b-128e-instruct",
                  "meta-llama/llama-4-scout-17b-16e-instruct", "llama-3.1-8b-instant"]
OLLAMA_URL = "http://localhost:11434/api/generate"
OLLAMA_MODEL = "llama3.2:3b"

# ---------- Safety settings ----------
AI_VIEWS = ["V_AI_ACCIDENTS", "V_AI_BLACKSPOTS", "V_AI_RISK", "V_AI_TICKETS_SUMMARY"]
NO_DATA_MSG = ("I don't have that data. I can only answer from the accident, blackspot, "
               "risk and ticket views in this system.")
FORBIDDEN = (r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|"
             r"EXEC|EXECUTE|BEGIN|DECLARE|COMMIT|ROLLBACK|CALL|DBMS_\w+|UTL_\w+)\b")
# Text columns whose real values are shown to the AI, so it filters with exact spellings
VALUE_HINTS = ["SEVERITY", "AREA", "DAY_OF_WEEK", "LIGHT_COND", "WEATHER", "SURFACE_COND",
               "COLLISION_TYPE", "CAUSE", "VEHICLE_TYPE", "DRIVER_AGE_BAND",
               "DRIVER_EXPERIENCE", "DRIVER_LICENSE_STATUS"]


# ---------- AI engine ----------
def pick_groq_model():
    """Ask Groq which models this key can use and pick the best available one."""
    r = requests.get(GROQ_MODELS_URL, timeout=30, headers={"Authorization": f"Bearer {GROQ_KEY}"})
    if r.status_code != 200:
        raise RuntimeError(f"Groq key check failed ({r.status_code}): {r.text[:300]}")
    available = [m["id"] for m in r.json()["data"]]
    for name in GROQ_PREFERRED:
        if name in available:
            return name
    text_models = [m for m in available
                   if not any(x in m for x in ("whisper", "tts", "guard", "embed"))]
    if not text_models:
        raise RuntimeError(f"No chat model available on this Groq key. Models: {available}")
    return text_models[0]


GROQ_MODEL = pick_groq_model() if GROQ_KEY else None
ENGINE = f"Groq {GROQ_MODEL}" if GROQ_KEY else f"Ollama {OLLAMA_MODEL}"


def llm(prompt):
    """Send one prompt to the AI and return its text reply. Temperature 0 = no creativity."""
    if GROQ_KEY:
        r = requests.post(GROQ_URL, timeout=60,
                          headers={"Authorization": f"Bearer {GROQ_KEY}"},
                          json={"model": GROQ_MODEL, "temperature": 0,
                                "messages": [{"role": "user", "content": prompt}]})
        if r.status_code != 200:
            raise RuntimeError(f"Groq error {r.status_code}: {r.text[:400]}")
        text = r.json()["choices"][0]["message"]["content"] or ""
    else:
        r = requests.post(OLLAMA_URL, timeout=180, json={
            "model": OLLAMA_MODEL, "prompt": prompt, "stream": False, "options": {"temperature": 0}})
        r.raise_for_status()
        text = r.json()["response"]
    # Some models show their thinking between <think> tags: drop it
    return re.sub(r"<think>.*?</think>", "", text, flags=re.S).strip()


# ---------- Database ----------
def connect(password, dsn="localhost:1521/XEPDB1"):
    """Connect as the read-only AI user; unqualified view names resolve to RTS_IMDS."""
    con = oracledb.connect(user="ai_reader", password=password, dsn=dsn)
    con.cursor().execute("ALTER SESSION SET CURRENT_SCHEMA = RTS_IMDS")
    return con


def describe_views(con):
    """Column list of every AI view, plus the real values of the main text columns."""
    cur = con.cursor()
    names = ",".join("'" + v + "'" for v in AI_VIEWS)
    cur.execute(f"""SELECT table_name, column_name, data_type FROM all_tab_columns
                    WHERE owner = 'RTS_IMDS' AND table_name IN ({names})
                    ORDER BY table_name, column_id""")
    views = {}
    for table, col, dtype in cur.fetchall():
        views.setdefault(table, []).append(f"{col} ({dtype})")
    lines = [f"{t}: " + ", ".join(cols) for t, cols in views.items()]

    lines.append("Exact values in V_AI_ACCIDENTS:")
    for col in VALUE_HINTS:
        cur.execute(f"SELECT DISTINCT {col} FROM v_ai_accidents WHERE {col} IS NOT NULL "
                    f"ORDER BY 1 FETCH FIRST 30 ROWS ONLY")
        lines.append(f"  {col}: " + ", ".join(repr(r[0]) for r in cur.fetchall()))
    return "\n".join(lines)


# ---------- Safety checks ----------
def extract_sql(text):
    """Take the SQL out of the AI's reply (remove ``` fences and a final semicolon)."""
    m = re.search(r"```(?:sql)?\s*(.*?)```", text, re.S | re.I)
    sql = (m.group(1) if m else text).strip()
    return sql.rstrip(";").strip()


def is_safe(sql):
    """One SELECT, no DML/DDL/PLSQL keywords, and every FROM/JOIN object is an AI view."""
    if not re.match(r"(?is)^\s*SELECT\b", sql) or ";" in sql:
        return False
    if re.search(FORBIDDEN, sql, re.I):
        return False
    objects = re.findall(r"(?i)\b(?:FROM|JOIN)\s+([A-Za-z_][\w$.]*)", sql)
    if not objects:
        return False
    return all(o.split(".")[-1].upper() in AI_VIEWS for o in objects)


# ---------- Main ----------
def ask(con, question, schema=None):
    """Returns {'answer', 'sql', 'rows'}. Never changes data, never invents numbers."""
    schema = schema or describe_views(con)

    # 1. Question -> one Oracle SELECT (or NO_DATA)
    raw = llm(f"""You write ONE Oracle SQL SELECT statement that answers the question.
Rules:
- Use ONLY these views and columns:
{schema}
- Use the exact values listed above when filtering text columns.
- Oracle syntax: use FETCH FIRST n ROWS ONLY (never LIMIT). No semicolon.
- If these views cannot answer the question, reply with exactly: NO_DATA
- Reply with the SQL only, no explanation.

Question: {question}
SQL:""")
    if "NO_DATA" in raw.upper():
        return {"answer": NO_DATA_MSG, "sql": None, "rows": None}

    sql = extract_sql(raw)
    if not is_safe(sql):
        return {"answer": "I can only run read-only questions on this system's views, so I won't answer that.",
                "sql": sql, "rows": None}

    # 2. Run it read-only on YOUR database, max 50 rows
    try:
        con.rollback()
        cur = con.cursor()
        cur.execute("SET TRANSACTION READ ONLY")
        cur.execute(f"SELECT * FROM ({sql}) FETCH FIRST 50 ROWS ONLY")
        cols = [c[0].lower() for c in cur.description]
        rows = pd.DataFrame(cur.fetchall(), columns=cols)
        con.rollback()
    except oracledb.DatabaseError as e:
        con.rollback()
        return {"answer": "I couldn't answer that from the data. Try asking it another way.",
                "sql": sql, "rows": None, "error": str(e).split("\n")[0]}

    if rows.empty:
        return {"answer": NO_DATA_MSG, "sql": sql, "rows": rows}

    # 3. Rows -> short answer, using only those rows
    used = sorted({v.lower() for v in AI_VIEWS if v.lower() in sql.lower()})
    answer = llm(f"""Answer the question using ONLY the data rows below. Do not add any fact or number
that is not in the rows. Use the numbers exactly as shown. Answer in 1 to 3 short sentences and end
with "(source: {', '.join(used)})". If the rows do not answer the question, reply with exactly: NO_DATA

Question: {question}
Rows (CSV):
{rows.to_csv(index=False)}
Answer:""")
    if "NO_DATA" in answer.upper():
        answer = NO_DATA_MSG
    return {"answer": answer, "sql": sql, "rows": rows}