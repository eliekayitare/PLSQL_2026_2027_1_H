"""
ask_core.py - "Ask your system": answers questions in normal words using
ONLY the project's v_ai_ views. Used by the terminal (ask_cli.py), the web
page (ask_web.py) and the notebook (ask_system.ipynb), so all three behave
the same way.

The AI plays one role: the SQL developer for this project.
How one question is handled:
  1. Write a query - the model turns the question into ONE SELECT over the
                     v_ai_ views. It replies NONE if the question is about
                     this system but the views do not hold the answer, and
                     OFF_TOPIC if the question is not about this system
                     (e.g. "what is the weather tomorrow?").
                     To write correct filters it is shown every view's
                     columns WITH their real values and date ranges, plus
                     worked examples.
  2. Check it      - Python refuses anything that is not a single SELECT
                     reading only v_ai_ views.
  3. Run it        - as AI_READER, an Oracle user that can only SELECT
                     from the v_ai_ views, so data can never be changed.
                     If Oracle rejects the query, or it returns no rows,
                     that goes back to the model for up to two more tries.
  4. Answer        - the model turns ONLY the rows returned into a short
                     answer in plain words; the code adds the source views.
"""

import re
import time

import pandas as pd
import requests

import db

SCOPE = (
    "hourly traffic volumes on the I-94 westbound highway (Minneapolis-St Paul, USA) "
    "from October 2012 to September 2018, and how they vary by hour, weekday, "
    "public holidays, rain and snow; monthly jam hours; hourly traffic forecasts "
    "for 1-7 October 2018 and the error of the two prediction methods; jam alerts; "
    "the roads and locations the system manages; road-work permits and their status; "
    "and the quality of the data load (rows loaded and rejected)"
)

UNRELATED_MSG = (
    "I can only answer questions about this system's traffic data: I-94 traffic "
    "from 2012 to 2018, the forecasts for 1-7 October 2018, jam alerts, roads, "
    "road-work permits and the data load. That question is outside it, so I can't answer it."
)
NO_DATA_MSG = "I don't have that data in this system."

DESCRIPTIONS = {
    "V_AI_HOURLY_PROFILE":   "average traffic by weekday and hour of day (holidays excluded)",
    "V_AI_DAY_TYPE_TRAFFIC": "average traffic on working days, weekends and public holidays",
    "V_AI_WEATHER_EFFECT":   "average working-day daytime traffic in each rain band and with/without snow",
    "V_AI_MONTHLY_TRAFFIC":  "per month: hours recorded, average hourly volume, jam hours and jam percentage",
    "V_AI_FORECASTS":        "hourly forecasts for 1-7 Oct 2018 by method; is_used_method='Y' marks the method the system uses",
    "V_AI_METHOD_ERRORS":    "average error (mae, vehicles/hour) of each prediction method; smaller is better",
    "V_AI_JAM_ALERTS":       "jam alerts with the forecast hour, volume, status and who acknowledged",
    "V_AI_PERMITS":          "road-work permits with road, location, times, status, requester and decider",
    "V_AI_LOAD_QUALITY":     "data load runs: rows read, loaded, rejected, and rejected rows per reason",
    "V_AI_LOCATIONS":        "the roads and locations the system manages",
}

EXAMPLES = """Examples (question -> reply):
Q: How busy is traffic at 8am on Mondays?
SELECT day_name, hour_of_day, avg_volume FROM v_ai_hourly_profile WHERE day_name = 'MON' AND hour_of_day = 8
Q: How many vehicles are expected on 2 October 2018 at 5pm?
SELECT forecast_hour, predicted_volume, traffic_level FROM v_ai_forecasts WHERE is_used_method = 'Y' AND forecast_hour = TO_DATE('2018-10-02 17:00', 'YYYY-MM-DD HH24:MI')
Q: Which hours are forecast as jams?
SELECT forecast_hour, predicted_volume FROM v_ai_forecasts WHERE is_used_method = 'Y' AND traffic_level = 'JAM' ORDER BY forecast_hour
Q: How much does rain affect traffic?
SELECT weather_factor, weather_band, avg_volume, hours_counted FROM v_ai_weather_effect ORDER BY sort_order
Q: What permits are currently active?
SELECT permit_id, road, location_name, start_ts, end_ts, status FROM v_ai_permits WHERE status IN ('REQUESTED', 'APPROVED') ORDER BY start_ts
Q: What roads are in the system?
SELECT road, location_name FROM v_ai_locations ORDER BY road, location_name
Q: How many alerts are in each status?
SELECT status, COUNT(*) AS alerts FROM v_ai_jam_alerts GROUP BY status
Q: What will the weather be tomorrow?
OFF_TOPIC
Q: How many accidents happened on I-94?
NONE"""

FORBIDDEN = r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|GRANT|REVOKE|TRUNCATE|EXECUTE|BEGIN|DECLARE|COMMIT|CALL)\b"
MAX_QUESTION_LENGTH = 500
MAX_ROWS = 50


def extract_sql(text):
    """Pull just the SQL out of the model's reply. Small models often wrap it
    in ``` fences or add an explanation before or after it."""
    text = text.strip()
    fenced = re.search(r"```(?:sql)?\s*(.*?)```", text, flags=re.S | re.I)
    if fenced:
        text = fenced.group(1).strip()
    if text.upper().startswith("OFF_TOPIC"):
        return "OFF_TOPIC"
    if text.upper().startswith("NONE"):
        return "NONE"
    start = re.search(r"\b(SELECT|WITH)\b", text, flags=re.I)
    if not start:
        return "OFF_TOPIC" if "OFF_TOPIC" in text.upper() else "NONE"
    sql_lines = []
    for line in text[start.start():].splitlines():
        if not line.strip():
            break                      # a blank line ends the query
        if re.match(r"\s*(note|this query|explanation|here|the query)\b", line, flags=re.I):
            break                      # the model started explaining
        sql_lines.append(line)
    return " ".join(" ".join(sql_lines).split()).rstrip(";").strip()


def views_in(sql, allowed):
    """The v_ai_ views a query reads, for the answer's source line."""
    names = re.findall(r"\b(?:FROM|JOIN)\s+([A-Z0-9_$#.\"]+)", sql.upper())
    found = []
    for name in names:
        name = name.replace('"', "").split(".")[-1]
        if name in allowed and name not in found:
            found.append(name)
    return found


def check_query(sql, allowed):
    """Return None if the query is safe to run, otherwise the reason it is refused."""
    upper = sql.upper()
    if not re.match(r"^\s*(SELECT|WITH)\b", upper):
        return "it is not a SELECT"
    if ";" in sql:
        return "it has more than one statement"
    if re.search(FORBIDDEN, upper):
        return "it contains a command that changes data"
    if re.search(r"\b(SYSDATE|CURRENT_DATE|SYSTIMESTAMP)\b", upper):
        return "SYSDATE_USED"
    names = re.findall(r"\b(?:FROM|JOIN)\s+([A-Z0-9_$#.\"]+)", upper)
    own_names = set(re.findall(r"(?:WITH|,)\s*([A-Z0-9_]+)\s+AS\s*\(", upper))  # WITH x AS (...)
    for name in names:
        name = name.replace('"', "").split(".")[-1]
        if name not in allowed and name != "DUAL" and name not in own_names:
            return f"UNKNOWN_VIEW:{name}"
    return None


def _describe_column(series, data_type):
    """A short note on what a column holds, so the model writes correct filters."""
    values = series.dropna()
    if values.empty:
        return "  (no values yet)"
    if data_type == "DATE":
        lo, hi = pd.to_datetime(values.min()), pd.to_datetime(values.max())
        return f"  from {lo:%Y-%m-%d %H:%M} to {hi:%Y-%m-%d %H:%M}"
    if data_type.startswith(("VARCHAR", "CHAR", "NVARCHAR")):
        distinct = sorted(values.astype(str).unique())
        shown = ", ".join(f"'{v}'" for v in distinct[:12])
        return f"  values: {shown}" + (" ..." if len(distinct) > 12 else "")
    try:
        return f"  range {values.min()} to {values.max()}"
    except TypeError:
        return ""


class Assistant:
    """One connection as AI_READER, reused for every question."""

    def __init__(self):
        self.conn = db.connect(as_ai=True)
        cols = db.read_sql(self.conn, r"""
            SELECT table_name, column_name, data_type
            FROM   all_tab_columns
            WHERE  owner = :o AND table_name LIKE 'V\_AI\_%' ESCAPE '\'
            ORDER  BY table_name, column_id""", {"o": db.OWNER})
        if cols.empty:
            raise RuntimeError("AI_READER cannot see any v_ai_ views. Run Part B of sql/10_ai_reader.sql.")
        self.allowed = set(cols.table_name)
        self.row_counts = {}

        # Read each view once (they are all small) to show the model real values.
        parts = []
        for view, g in cols.groupby("table_name"):
            data = db.read_sql(self.conn, f"SELECT * FROM {view} WHERE ROWNUM <= 2000")
            self.row_counts[view] = len(data)
            parts.append(f"{view}  -- {DESCRIPTIONS.get(view, '')} ({len(data)} rows)")
            for column, data_type in zip(g.column_name, g.data_type):
                note = _describe_column(data[column.lower()], data_type) if column.lower() in data else ""
                parts.append(f"    {column.lower()} {data_type}{note}")
        self.catalog = "\n".join(parts)

    @property
    def empty_views(self):
        return [v for v, n in self.row_counts.items() if n == 0]

    # --- the model --------------------------------------------------------
    @staticmethod
    def ask_llm(prompt):
        """Send one prompt to the model in .env and return its text reply."""
        if db.LLM_PROVIDER == "api":
            return Assistant._ask_api(prompt)
        try:
            reply = requests.post(db.OLLAMA_URL, json={
                "model": db.OLLAMA_MODEL, "prompt": prompt, "stream": False,
                "options": {"temperature": 0}}, timeout=300)
            reply.raise_for_status()
        except requests.exceptions.ConnectionError:
            raise RuntimeError(f"Cannot reach Ollama at {db.OLLAMA_URL}. Is Ollama running?")
        return reply.json()["response"].strip()

    @staticmethod
    def _ask_api(prompt):
        """Online model through an OpenAI-compatible chat API (Groq, OpenRouter, Gemini...)."""
        if not db.LLM_API_KEY:
            raise RuntimeError("LLM_API_KEY is missing from the .env file.")
        url = f"{db.LLM_API_BASE}/chat/completions"
        headers = {"Authorization": f"Bearer {db.LLM_API_KEY}", "Content-Type": "application/json"}
        body = {"model": db.LLM_MODEL, "temperature": 0,
                "messages": [{"role": "user", "content": prompt}]}
        for attempt in range(2):
            try:
                reply = requests.post(url, headers=headers, json=body, timeout=120)
            except requests.exceptions.ConnectionError:
                raise RuntimeError(f"Cannot reach {db.LLM_API_BASE}. Check your internet connection.")
            if reply.status_code == 429 and attempt == 0:      # rate limit: wait once, then retry
                wait = min(float(reply.headers.get("retry-after", 10) or 10), 30)
                time.sleep(wait)
                continue
            if reply.status_code == 429:
                raise RuntimeError("The free API limit is reached for now. Wait a minute "
                                   "(or until tomorrow for the daily limit), or switch to Ollama in .env.")
            if reply.status_code in (401, 403):
                raise RuntimeError("The API key was refused. Check LLM_API_KEY in .env.")
            if reply.status_code == 404 or "model" in reply.text.lower() and reply.status_code == 400:
                raise RuntimeError(f"The API does not know the model '{db.LLM_MODEL}'. "
                                   "Check LLM_MODEL in .env against the provider's model list.")
            reply.raise_for_status()
            return (reply.json()["choices"][0]["message"].get("content") or "").strip()
        raise RuntimeError("The API did not answer.")

    def write_query(self, question, feedback=None):
        prompt = f"""You are the SQL developer for the I-94 Traffic Jam Prediction system.
Your only job: turn the user's question into ONE Oracle 11g SQL query.

These views are the ONLY tables that exist. Each column shows the values it really holds:
{self.catalog}

What the system holds: {SCOPE}.

Reply with exactly one of these, and nothing else:
- the SQL query, if these views can answer the question;
- NONE, if the question is about this traffic system but the views do not hold the
  answer (e.g. accidents, traffic after 7 October 2018, other roads' traffic);
- OFF_TOPIC, if the question is not about this traffic system at all
  (e.g. the weather tomorrow, politics, general knowledge, writing poems).

Query rules:
- Use the view and column names exactly as listed. Filter only with the values listed.
- Only SELECT. Oracle 11g: use ROWNUM to limit rows, never FETCH FIRST or LIMIT.
- Dates: compare with TO_DATE('2018-10-02 17:00', 'YYYY-MM-DD HH24:MI').
- The system's "today" is 30 September 2018. "Current", "now", "latest", "next week"
  mean what is stored in the views; never use SYSDATE or CURRENT_DATE.
- For forecasts, use is_used_method = 'Y' unless the question asks about a method.
- Column aliases are one word with no spaces. Never use TOP, LIMIT, ILIKE or TRUE/FALSE.
- No explanation, no markdown, no semicolon.

{EXAMPLES}
"""
        if feedback:
            prompt += f"\nYour previous reply was: {feedback}\nWrite a corrected reply.\n"
        prompt += f"\nQ: {question}\n"
        return extract_sql(self.ask_llm(prompt))

    def answer_from_rows(self, question, rows):
        prompt = f"""You explain database results to a user in plain words.
The rows below are the exact result of a query written to answer the question. They are
already filtered and sorted, so they ARE the answer: say what they show.
- If the question asks for the last, latest, newest, first, highest or lowest, it is the FIRST row.
- Use only these rows and copy the numbers, dates and names exactly as given.
- 1-3 sentences. Do not mention SQL, queries or rows.

Question: {question}
Result:
{rows.to_string(index=False, max_rows=MAX_ROWS)}
Answer:"""
        return self.ask_llm(prompt).strip()

    @staticmethod
    def _says_no_data(answer):
        text = answer.lower()
        return (not text or "don't have" in text or "do not have" in text
                or "no data" in text or "not available" in text or "cannot answer" in text)

    def _run(self, sql):
        return db.read_sql(self.conn, f"SELECT * FROM ({sql}) WHERE ROWNUM <= {MAX_ROWS}")

    # --- one question, start to finish -------------------------------------
    def ask(self, question):
        """Returns a dict: question, status, answer, sql.
        status is one of: answered, unrelated, no_data, refused, error."""
        question = (question or "").strip()
        result = {"question": question, "status": "", "answer": "", "sql": None, "table": None}

        if not question:
            return {**result, "status": "error", "answer": "Please type a question."}
        if len(question) > MAX_QUESTION_LENGTH:
            return {**result, "status": "refused",
                    "answer": f"Please keep the question under {MAX_QUESTION_LENGTH} characters."}
        try:
            # 1-3. Write a query, check it, run it. Mistakes the model can fix
            #      (Oracle error, no rows, unknown view, SYSDATE) go back to it,
            #      up to two more tries.
            sql, feedback, rows = None, None, None
            for attempt in range(3):
                sql = self.write_query(question, feedback)
                if sql == "OFF_TOPIC":
                    return {**result, "status": "unrelated", "answer": UNRELATED_MSG}
                if sql == "NONE":
                    return {**result, "status": "no_data", "answer": NO_DATA_MSG}

                problem = check_query(sql, self.allowed)
                if problem == "SYSDATE_USED":
                    feedback = f"{sql}\nIt used SYSDATE. The data ends in 2018; use the stored rows or fixed 2018 dates."
                    continue
                if problem and problem.startswith("UNKNOWN_VIEW:"):
                    feedback = f"{sql}\n{problem.split(':')[1]} does not exist. Use only the listed v_ai_ views."
                    continue
                if problem:
                    return {**result, "status": "refused", "sql": sql,
                            "answer": f"I did not run the query because {problem}. {NO_DATA_MSG}"}
                try:
                    rows = self._run(sql)
                except Exception as err:
                    feedback = f"{sql}\nOracle rejected it: {str(err).splitlines()[0]}"
                    rows = None
                    continue
                if rows.empty and attempt < 2:
                    feedback = (f"{sql}\nIt returned no rows. The filters are probably wrong: "
                                "use only the values and date ranges listed for each column.")
                    continue
                break

            result["sql"] = sql
            if rows is None:
                return {**result, "status": "error",
                        "answer": "I could not build a working query for that question. "
                                  "Try asking it more simply, one thing at a time."}
            if rows.empty:
                return {**result, "status": "no_data",
                        "answer": f"The query found no matching rows. {NO_DATA_MSG}"}

            # 4. Answer from the rows only; the code adds the source.
            #    Rows came back, so a "no data" reply from the model is wrong:
            #    in that case the result table speaks for itself.
            result["table"] = rows.head(10).to_string(index=False)
            answer = self.answer_from_rows(question, rows)
            if self._says_no_data(answer):
                answer = "Here is what the system holds for that question (see the result below)."
            sources = views_in(sql, self.allowed)
            if sources:
                answer += f" (Source: {', '.join(s.lower() for s in sources)})"
            return {**result, "status": "answered", "answer": answer}

        except Exception as err:
            return {**result, "status": "error", "answer": f"Something went wrong: {str(err).splitlines()[0]}"}

    def close(self):
        self.conn.close()


def print_result(result):
    """Plain-text output for the terminal and the notebook."""
    print("QUESTION:", result["question"])
    if result.get("sql"):
        print("SQL:     ", result["sql"])
    print("ANSWER:  ", result["answer"])
    if result.get("table"):
        print(result["table"])
    print()
