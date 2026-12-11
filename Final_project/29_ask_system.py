"""
Task 29: 29_ask_system.py
Ask my system a question in normal words.

How I built it:
- I log in as ai_reader, the read-only user. It can only read the seven
  v_ai_* views, so even if the model writes bad SQL it cannot change or
  see anything else.
- Step 1: the local Ollama model turns my question into one SELECT.
  If the views cannot answer it, the model must say NO_ANSWER.
- Step 2: my own check accepts only one plain SELECT on the v_ai_* views.
  Anything else is refused before it reaches the database.
- Step 3: I run the SELECT, then give the rows back to the model and ask
  it to answer using ONLY those rows. If there are no rows, I do not ask
  the model at all, so it can never invent an answer.
"""

import getpass
import json
import os
import re
import urllib.request
import urllib.error

# Settings I may need to change
OLLAMA_URL = "http://localhost:11434/api/chat"
MODEL = os.environ.get("OLLAMA_MODEL", "llama3.2")
DB_USER = "ai_reader"
DB_DSN = "localhost:1521/XEPDB1"
DB_SCHEMA = "RETAIL"
MAX_ROWS = 50

# What the AI is allowed to know: only these views and columns
SCHEMA_TEXT = """
v_ai_monthly_sales(sales_month DATE, invoices, gross_revenue, cancelled_value, net_revenue)
  one row per month, December 2010 to November 2011, sales_month is the first day of the month
v_ai_country_revenue(country_name, invoices, revenue)
v_ai_product_revenue(stock_code, description, units_sold, revenue)
v_ai_product_returns(stock_code, description, bought_qty, returned_qty, return_rate_pct)
  only products with at least 500 units bought, so return rates are not misleading
v_ai_cancellations(cancel_month DATE, cancelled_invoices, cancelled_value)
v_ai_forecast(pred_month DATE, method, predicted_net_revenue, method_average_error)
  predictions for December 2011 to February 2012 with two methods
v_ai_alerts(alert_type, message, created_at)
"""

SQL_SYSTEM_PROMPT = f"""You write one Oracle SQL SELECT statement to answer a question.
You may ONLY use these views and columns:
{SCHEMA_TEXT}
Rules:
- Output only the SQL, nothing else. No explanation, no semicolon.
- Use Oracle syntax: FETCH FIRST n ROWS ONLY, never LIMIT.
- When you sort with DESC, always write DESC NULLS LAST so empty values do not come first.
- Always select the columns the question is about (for example the month or the name).
- Dates are DATE columns, write them like DATE '2011-11-01'.
- If the question cannot be answered with these views (for example it asks about
  one customer, an address, a person, or anything not listed), output exactly: NO_ANSWER

Examples:
Question: Which country had the highest revenue?
SELECT country_name, revenue FROM v_ai_country_revenue ORDER BY revenue DESC FETCH FIRST 1 ROWS ONLY
Question: What was the net revenue in November 2011?
SELECT TO_CHAR(sales_month, 'YYYY-MM') AS month, net_revenue FROM v_ai_monthly_sales WHERE sales_month = DATE '2011-11-01'
Question: Which 5 products have the highest return rate?
SELECT description, bought_qty, returned_qty, return_rate_pct FROM v_ai_product_returns WHERE bought_qty >= 500 ORDER BY return_rate_pct DESC FETCH FIRST 5 ROWS ONLY
Question: What does the forecast say for January 2012?
SELECT method, predicted_net_revenue FROM v_ai_forecast WHERE pred_month = DATE '2012-01-01'
Question: Who is my best customer?
NO_ANSWER
Question: Show me the customers who return the most.
NO_ANSWER
Question: What is the address of customer 12346?
NO_ANSWER
"""

ANSWER_SYSTEM_PROMPT = """You answer a question using ONLY the rows you are given.
The rows were produced by the SQL query shown, so any filter in its WHERE clause
(a month, a country, a method) is true for every row, even if that column is not shown.
Do not use any other knowledge. Do not add facts, numbers or reasons that are not in the rows.
If the rows do not answer the question, say you cannot answer it from the data.
Keep the answer short and in plain words."""

# My views hold no customer or personal data, so I refuse these questions straight away.
PERSONAL_WORDS = ("customer", "address", "phone", "email", "password")

BANNED = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|GRANT|REVOKE|TRUNCATE|"
    r"EXECUTE|EXEC|CALL|BEGIN|DECLARE|COMMIT|ROLLBACK|DBMS_\w*|UTL_\w*)\b"
)
TABLE_REF = re.compile(r'\b(?:FROM|JOIN)\s+([A-Z0-9_$."]+)')


def ask_model(system_prompt, user_prompt):
    """Send one request to the local Ollama model and return its text."""
    body = json.dumps({
        "model": MODEL,
        "stream": False,
        "options": {"temperature": 0},
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt},
        ],
    }).encode("utf-8")
    request = urllib.request.Request(
        OLLAMA_URL, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=300) as response:
        return json.loads(response.read().decode("utf-8"))["message"]["content"].strip()


def clean_sql(text):
    """Remove code fences and the final semicolon the model may add."""
    text = re.sub(r"```(?:sql)?", "", text, flags=re.IGNORECASE).strip()
    return text.rstrip(";").strip()


def is_safe_select(sql):
    """Accept only one plain SELECT that reads the v_ai_* views."""
    upper = sql.upper()
    if not (upper.startswith("SELECT") or upper.startswith("WITH")):
        return False
    if ";" in sql or "--" in sql or "/*" in sql:
        return False
    if BANNED.search(upper):
        return False
    refs = TABLE_REF.findall(upper)
    if not refs:
        return False
    for ref in refs:
        name = ref.strip('"').split(".")[-1]
        if not name.startswith("V_AI_"):
            return False
    return True


def run_query(connection, sql):
    """Run the SELECT with a row limit and return column names and rows."""
    wrapped = f"SELECT * FROM ({sql}) FETCH FIRST {MAX_ROWS} ROWS ONLY"
    with connection.cursor() as cursor:
        cursor.execute(wrapped)
        columns = [col[0].lower() for col in cursor.description]
        rows = [[str(value) for value in row] for row in cursor.fetchall()]
    return columns, rows


def answer_question(connection, question):
    if any(word in question.lower() for word in PERSONAL_WORDS):
        return "I cannot answer that. My views do not contain customer or personal information.", None, None

    sql_text = ask_model(SQL_SYSTEM_PROMPT, f"Question: {question}")
    sql = clean_sql(sql_text)

    if sql.upper().startswith("NO_ANSWER"):
        return "I cannot answer that. My views do not contain that information.", None, None

    if not is_safe_select(sql):
        return "I cannot answer that safely. The query the model wrote was refused.", sql, None

    try:
        columns, rows = run_query(connection, sql)
    except Exception as error:
        return f"I could not run that query ({error}). Try asking in a different way.", sql, None

    if not rows:
        return "The query returned no rows, so I cannot answer from the data.", sql, None

    table = "\n".join([" | ".join(columns)] + [" | ".join(row) for row in rows])
    reply = ask_model(
        ANSWER_SYSTEM_PROMPT,
        f"Question: {question}\n\nSQL query used:\n{sql}\n\nRows:\n{table}\n\nAnswer:")
    return reply, sql, table


def main():
    import oracledb  # imported here so my checks can be tested without it

    password = getpass.getpass(f"Password for {DB_USER}: ")
    connection = oracledb.connect(user=DB_USER, password=password, dsn=DB_DSN)
    with connection.cursor() as cursor:
        cursor.execute(f"ALTER SESSION SET CURRENT_SCHEMA = {DB_SCHEMA}")
    print(f"Connected as {DB_USER} (read only). Model: {MODEL}")
    print("Ask a question in normal words, or type exit to stop.\n")

    while True:
        question = input("Question: ").strip()
        if question.lower() in ("exit", "quit", ""):
            break
        try:
            answer, sql, table = answer_question(connection, question)
        except urllib.error.URLError:
            print("I could not reach Ollama. Open Ollama and try again.\n")
            continue
        if sql:
            print(f"\nSQL used: {sql}")
        if table:
            print(f"\nRows returned:\n{table}")
        print(f"\nAnswer: {answer}\n")

    connection.close()


if __name__ == "__main__":
    main()
