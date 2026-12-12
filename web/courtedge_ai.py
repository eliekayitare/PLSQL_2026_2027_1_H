"""Ask CourtEdge - the AI assistant logic, shared by the terminal app and the web app.

Flow for every question:
  1. the language model (Groq) turns the question into ONE SELECT statement, or NO_DATA
  2. check_sql() refuses anything that is not a single SELECT on an approved v_ai_* view
  3. Oracle runs it as AI_READER, a login that can only read the five v_ai_* views
  4. the model writes the answer using ONLY the rows Oracle returned

Secrets (AI_READER_PASSWORD, GROQ_API_KEY) are read from the project's .env file.
"""
import re
import sys
from pathlib import Path

import oracledb
import requests

# reuse connect() / query() and the .env loading from notebooks/courtedge_db.py
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "notebooks"))
from courtedge_db import connect, query  # noqa: E402
import os  # noqa: E402  (after courtedge_db, which loads .env)

GROQ_URL = "https://api.groq.com/openai/v1"
# Groq retires models from time to time: the first one in this list that the key can use is chosen
PREFERRED_MODELS = ["openai/gpt-oss-120b", "llama-3.3-70b-versatile", "openai/gpt-oss-20b",
                    "qwen/qwen3-32b", "llama-3.1-8b-instant"]

NO_DATA = "I don't have that data in CourtEdge."

FORBIDDEN = re.compile(r"\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|"
                       r"execute|exec|begin|declare|commit|rollback|call|lock)\b", re.I)

SQL_PROMPT = '''You write Oracle SQL for a volleyball database. Use ONLY these views and columns:
{schema}

Facts about the values:
- season looks like '2017/18' (seasons 2013/14 to 2018/19)
- competition is 'Men' or 'Women'
- attack_eff is attack efficiency (higher is better); kill_pct and the *_pct columns are percentages
- position is one of: Setter, Outside spiker, Middle block, Diagonal, Libero, Universal

Rules: reply with ONE Oracle SELECT statement and nothing else, no explanation.
Use FETCH FIRST n ROWS ONLY to limit rows. Compare text with = and exact values above.
To count rows, count a named column, for example COUNT(player_name); never write COUNT(*).
If these views cannot answer the question, reply exactly: NO_DATA

Examples:
Question: Which 3 men's teams had the most wins in 2016/17?
SQL: SELECT team_name, wins, losses FROM v_ai_team_season WHERE season = '2016/17' AND competition = 'Men' ORDER BY wins DESC FETCH FIRST 3 ROWS ONLY
Question: Who scored the most points for Dresdner SC in 2018/19?
SQL: SELECT player_name, total_points FROM v_ai_player_season WHERE team_name LIKE '%Dresdner SC%' AND season = '2018/19' ORDER BY total_points DESC FETCH FIRST 1 ROWS ONLY
Question: What is the weather in Kigali?
SQL: NO_DATA

Question: {question}
SQL:'''

ANSWER_PROMPT = '''You are Ask CourtEdge, a volleyball analytics assistant.
Question: {question}
These rows come from the CourtEdge database (CSV):
{rows}

Answer the question in 1-3 short sentences using ONLY these rows. Do not add facts or numbers that
are not in the rows. If the rows do not answer the question, say "I don't have that data."'''


class AskCourtEdge:
    def __init__(self):
        key = os.environ.get("GROQ_API_KEY")
        if not key:
            raise RuntimeError("GROQ_API_KEY is missing from the .env file")
        self.headers = {"Authorization": f"Bearer {key}", "Content-Type": "application/json"}
        self.model = self._pick_model()
        self.conn = self._connect()
        cols = query(self.conn, '''
            SELECT LOWER(table_name) AS view_name, LOWER(column_name) AS column_name
            FROM   all_tab_columns
            WHERE  owner = 'COURTEDGE' AND table_name LIKE 'V!_AI!_%' ESCAPE '!'
            ORDER  BY table_name, column_id''')
        self.allowed_views = sorted(cols.view_name.unique())
        self.schema = "\n".join(
            f"{v}({', '.join(cols[cols.view_name == v].column_name)})" for v in self.allowed_views)

    # ---------- setup ----------
    def _pick_model(self):
        r = requests.get(f"{GROQ_URL}/models", headers=self.headers, timeout=30)
        r.raise_for_status()
        available = {m["id"] for m in r.json()["data"]}
        model = next((m for m in PREFERRED_MODELS if m in available), None)
        if not model:
            raise RuntimeError("none of PREFERRED_MODELS is available: " + ", ".join(sorted(available)))
        return model

    @staticmethod
    def _connect():
        conn = connect("AI_READER")
        with conn.cursor() as cur:
            # unqualified names (v_ai_matches) mean COURTEDGE.v_ai_matches; rights do not change
            cur.execute("ALTER SESSION SET CURRENT_SCHEMA = COURTEDGE")
        return conn

    # ---------- the safety check ----------
    def check_sql(self, sql):
        """Return a safe, row-limited statement, or raise ValueError with the reason it is refused."""
        sql = re.sub(r"^```(sql)?|```$", "", sql.strip(), flags=re.I).strip().rstrip(";").strip()
        if not re.match(r"^(select|with)\b", sql, re.I):
            raise ValueError("only SELECT statements are allowed")
        if ";" in sql:
            raise ValueError("only one statement is allowed")
        if FORBIDDEN.search(sql):
            raise ValueError("the query contains a forbidden command")
        sources = re.findall(r"\b(?:from|join)\s+([a-z_][\w$.]*)", sql, re.I)
        for s in sources:
            name = s.lower().split(".")[-1]
            if s.lower().split(".")[0] not in ("courtedge", name) or name not in self.allowed_views:
                raise ValueError(f"'{s}' is not one of the approved views")
        if not sources:
            raise ValueError("the query does not read an approved view")
        return f"SELECT * FROM ({sql}) FETCH FIRST 50 ROWS ONLY"

    # ---------- the model ----------
    def _ask_model(self, prompt):
        r = requests.post(f"{GROQ_URL}/chat/completions", headers=self.headers, timeout=60,
                          json={"model": self.model, "temperature": 0,
                                "messages": [{"role": "user", "content": prompt}]})
        r.raise_for_status()
        text = r.json()["choices"][0]["message"]["content"] or ""
        return re.sub(r"<think>.*?</think>", "", text, flags=re.S).strip()

    # ---------- one question ----------
    def ask(self, question):
        """Return a dict: question, sql, rows (DataFrame or None), answer, note."""
        result = {"question": question, "sql": None, "rows": None, "answer": NO_DATA, "note": None}
        sql = self._ask_model(SQL_PROMPT.format(schema=self.schema, question=question))
        sql = re.sub(r"^\s*sql\s*:\s*", "", sql, flags=re.I)
        sql = re.sub(r"^```(sql)?|```$", "", sql.strip(), flags=re.I).strip()
        sql = " ".join(sql.split("\n\n")[0].split())
        if "NO_DATA" in sql.upper():
            result["note"] = "The model said these views cannot answer the question."
            return result
        result["sql"] = sql
        try:
            safe_sql = self.check_sql(sql)
        except ValueError as e:
            result["note"] = f"REFUSED by the safety check: {e}"
            return result
        try:
            rows = query(self.conn, safe_sql)
        except oracledb.DatabaseError as e:
            result["note"] = "Oracle: " + e.args[0].message.splitlines()[0]
            result["answer"] = "I could not answer that from the data."
            if not self.conn.is_healthy():          # an Oracle internal error can close the session
                self.conn = self._connect()
            return result
        if rows.empty:
            result["note"] = "Oracle returned no rows."
            return result
        result["rows"] = rows
        result["answer"] = self._ask_model(
            ANSWER_PROMPT.format(question=question, rows=rows.to_csv(index=False)))
        return result

    def try_direct(self, sql):
        """Run a statement straight on Oracle as AI_READER (no safety check) to prove Oracle refuses it."""
        try:
            with self.conn.cursor() as cur:
                cur.execute(sql)
            return "ALLOWED (this should not happen)"
        except oracledb.DatabaseError as e:
            return "REFUSED by Oracle: " + e.args[0].message.splitlines()[0]

    def close(self):
        self.conn.close()
