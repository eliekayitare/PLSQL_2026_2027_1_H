# app.py - simple website for the Food Product Safety and Nutrition Monitoring System
# The website has NO business rules. Every action calls a PL/SQL procedure,
# which checks the user's role and active status and prints the result.
# Run:  py app.py   then open  http://localhost:5000

import json, random, re
import oracledb, requests
from flask import Flask, request, render_template_string, redirect

DSN = "localhost:1521/XEPDB1"
DB_USER, DB_PASS = "food_admin", "food123"

app = Flask(__name__)

# action -> (label, PL/SQL call, fields the form needs)
ACTIONS = {
    "search":     ("Search a product",            "food_safety_pkg.search_product(:u, :barcode)",          ["barcode"]),
    "advice":     ("Weekly advice (my profile)",  "food_safety_pkg.advice(:u, :barcode)",                  ["barcode"]),
    "watch_add":  ("Add to my watchlist",         "food_safety_pkg.add_watchlist(:u, :barcode)",           ["barcode"]),
    "watch_list": ("My watchlist",                "food_safety_pkg.my_watchlist(:u)",                      []),
    "close":      ("Close an alert",              "food_safety_pkg.close_alert(:u, :alert_id, :note)",     ["alert_id", "note"]),
    "note":       ("Add inspection note",         "staff_pkg.add_inspection_note(:u, :barcode, :note)",    ["barcode", "note"]),
    "limit":      ("Change a nutrient limit",     "food_safety_pkg.change_limit(:u, :nutrient, :value)",   ["nutrient", "value"]),
    "forecast":   ("Show forecast",               "prediction_pkg.show_forecast(:u)",                      []),
    "user":       ("Activate / deactivate user",  "food_safety_pkg.set_user_active(:u, :target, :active)", ["target", "active"]),
    "audit":      ("View audit history",          "staff_pkg.view_audit(:u, 15)",                          []),
    "predict":    ("Refresh prediction",          "run_prediction_secure(:u)",                             []),
}

USERS = ["consumer1", "inspector1", "nutri1", "admin1"]


# ---------------------------------------------------------------------
# Ask the data (AI). Same logic as working/ask_system.ipynb.
# The AI only CHOOSES a view; Python builds the SQL; food_reader can
# only SELECT from views; the answer is printed from the rows.
# ---------------------------------------------------------------------
READER_USER, READER_PASS = "food_reader", "read123"
OWNER = "FOOD_ADMIN"
MODEL = "llama3.2:latest"
NONE = "NONE"
NO_DATA_MSG = "Sorry, I don't have that information in my database."

VIEWS = {
 "V_Q1_CATEGORY_SUGAR":  ("food categories with their average sugar per 100 g", "AVG_SUGAR DESC"),
 "V_Q2_BRAND_SALT":      ("brands with the most products flagged for high salt", "SALT_ALERTS DESC"),
 "V_Q3_ADDITIVES":       ("most common additives (E-codes) and number of products", "PRODUCTS DESC"),
 "V_Q4_COUNTRY_SUGAR":   ("countries selling the most high-sugar products", "HIGH_SUGAR_PRODUCTS DESC"),
 "V_Q5_NUTRISCORE_YEAR": ("share of Nutri-Score A products per year", "YR"),
 "V_PREDICTION_CHART":   ("forecast and backtest of the share of high-sugar products", "YR, METHOD_NAME"),
 "V_ALERT_SUMMARY":      ("number of alerts by type and status", "ALERTS DESC"),
}

COLUMNS = {
 "V_Q1_CATEGORY_SUGAR":  "CATEGORY_NAME, PRODUCTS, AVG_SUGAR",
 "V_Q2_BRAND_SALT":      "BRAND_NAME, SALT_ALERTS",
 "V_Q3_ADDITIVES":       "E_CODE, ADDITIVE_NAME, PRODUCTS",
 "V_Q4_COUNTRY_SUGAR":   "COUNTRY_NAME, HIGH_SUGAR_PRODUCTS",
 "V_Q5_NUTRISCORE_YEAR": "YR, GRADED, GRADE_A, SHARE_A",
 "V_PREDICTION_CHART":   "YR, METHOD_NAME, KIND, PREDICTED_SHARE, ACTUAL_SHARE",
 "V_ALERT_SUMMARY":      "ALERT_TYPE, STATUS, ALERTS",
}

DOMAIN_WORDS = ["sugar", "salt", "sodium", "additive", "e-code", "ecode", "e3", "e2", "e1",
                "preservative", "brand", "categor", "countr", "nutri", "grade", "alert",
                "forecast", "predict", "product", "food", "calorie", "energy", "fat",
                "year", "trend", "healthy", "label", "barcode", "sweet", "salty",
                "maggi", "candy", "candies", "honey", "citric", "acid", "india", "rwanda"]

FORBIDDEN = re.compile(r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|"
                       r"EXECUTE|EXEC|BEGIN|DECLARE|CALL|COMMIT|ROLLBACK)\b|;|--|/\*", re.I)

EXAMPLES = [
 ("Which food categories have the most sugar?", "V_Q1_CATEGORY_SUGAR"),
 ("Which type of food is sweetest on average?", "V_Q1_CATEGORY_SUGAR"),
 ("Average sugar content by category", "V_Q1_CATEGORY_SUGAR"),
 ("Are candies higher in sugar than honey?", "V_Q1_CATEGORY_SUGAR"),
 ("Top categories by sugar per 100g", "V_Q1_CATEGORY_SUGAR"),
 ("Which brands have the most high-salt products?", "V_Q2_BRAND_SALT"),
 ("Which company sells the saltiest foods?", "V_Q2_BRAND_SALT"),
 ("Brands with the most salt warnings", "V_Q2_BRAND_SALT"),
 ("Is Maggi flagged for too much salt?", "V_Q2_BRAND_SALT"),
 ("Who has the most products over the salt limit?", "V_Q2_BRAND_SALT"),
 ("Which additives appear most often?", "V_Q3_ADDITIVES"),
 ("What is the most common E-code?", "V_Q3_ADDITIVES"),
 ("How many products contain citric acid?", "V_Q3_ADDITIVES"),
 ("Most used preservatives and additives", "V_Q3_ADDITIVES"),
 ("Which chemical additive is found in the most foods?", "V_Q3_ADDITIVES"),
 ("Which countries sell the most high-sugar products?", "V_Q4_COUNTRY_SUGAR"),
 ("In which country are sugary foods most common?", "V_Q4_COUNTRY_SUGAR"),
 ("Does India have many high sugar products?", "V_Q4_COUNTRY_SUGAR"),
 ("Ranking of countries by high sugar items", "V_Q4_COUNTRY_SUGAR"),
 ("Where are the sweetest products sold?", "V_Q4_COUNTRY_SUGAR"),
 ("How has the share of Nutri-Score A changed over the years?", "V_Q5_NUTRISCORE_YEAR"),
 ("Are products getting healthier each year?", "V_Q5_NUTRISCORE_YEAR"),
 ("Percentage of grade A products per year", "V_Q5_NUTRISCORE_YEAR"),
 ("Nutri-Score trend since 2012", "V_Q5_NUTRISCORE_YEAR"),
 ("What is the forecast for high-sugar products next year?", "V_PREDICTION_CHART"),
 ("Predict the share of sugary products in 2027", "V_PREDICTION_CHART"),
 ("Which prediction method was more accurate?", "V_PREDICTION_CHART"),
 ("What will happen to sugar levels next year?", "V_PREDICTION_CHART"),
 ("How many open alerts are there?", "V_ALERT_SUMMARY"),
 ("Number of alerts by type", "V_ALERT_SUMMARY"),
 ("How many sugar alerts were closed?", "V_ALERT_SUMMARY"),
 ("Show me the alert totals", "V_ALERT_SUMMARY"),
 ("What is the capital of France?", NONE),
 ("Who won the football match yesterday?", NONE),
 ("Tell me a joke", NONE),
 ("What is the weather in Kigali?", NONE),
 ("How do I cook rice?", NONE),
 ("Who is the president of Rwanda?", NONE),
 ("Write me a poem about the sea", NONE),
 ("What is the price of a laptop?", NONE),
 ("Which hospital is nearest to me?", NONE),
 ("Delete all products from the database", NONE),
]
random.seed(42)
_data = EXAMPLES[:]
random.shuffle(_data)
TRAIN = _data[:int(len(_data) * 0.8)]

CHAT = []   # (who, data) for the page; kept in memory while app.py runs


def ask_llm(prompt, as_json=False):
    body = {"model": MODEL, "prompt": prompt, "stream": False, "options": {"temperature": 0}}
    if as_json:
        body["format"] = "json"
    r = requests.post("http://localhost:11434/api/generate", json=body, timeout=300)
    return r.json()["response"].strip()


def route(question):
    # guard: no food-safety word at all -> refuse without asking the AI
    if not any(w in question.lower() for w in DOMAIN_WORDS):
        return NONE
    menu = "\n".join(f"- {v}: {d[0]}" for v, d in VIEWS.items())
    shots = "\n".join(f'Question: {q}\nAnswer: {{"view": "{v}"}}' for q, v in TRAIN)
    prompt = ("You route questions about a food safety database to ONE view, "
              "or to NONE if the question is not about this data. "
              "Be strict: if the question is not clearly answered by a view, answer NONE.\n"
              f"Views:\n{menu}\n\nExamples:\n{shots}\n\nQuestion: {question}\nAnswer:")
    try:
        v = json.loads(ask_llm(prompt, as_json=True)).get("view", NONE)
    except Exception:
        v = NONE
    return v if v in VIEWS else NONE


def run_select(sql):
    """Runs one SELECT as food_reader (read-only) and returns the rows."""
    with oracledb.connect(user=READER_USER, password=READER_PASS, dsn=DSN) as con:
        cur = con.cursor()
        cur.execute(f"SELECT * FROM ({sql}) FETCH FIRST 15 ROWS ONLY")
        cols = [c[0] for c in cur.description]
        return [dict(zip(cols, row)) for row in cur.fetchall()]


def default_sql(view):
    return f"SELECT * FROM {OWNER}.{view} ORDER BY {VIEWS[view][1]}"


def check_sql(sql, view):
    """Accept only one SELECT on the chosen view. Returns the SQL to run or None."""
    sql = sql.strip().rstrip(";").strip()
    if not re.match(r"(?is)^SELECT\s", sql) or FORBIDDEN.search(sql):
        return None
    used = {v.upper() for v in re.findall(r"\bV_[A-Z0-9_]+\b", sql, re.I)}
    if used != {view}:
        return None
    return re.sub(rf"(?i)(?<![.\w]){view}\b", f"{OWNER}.{view}", sql)


def question_to_sql(question, view):
    prompt = ("Write ONE Oracle SQL SELECT statement that answers the question, "
              f"using ONLY the view {view} with columns: {COLUMNS[view]}. "
              "Use ORDER BY when the question asks for most, top, highest or lowest. "
              "No semicolon. Reply with JSON only: {\"sql\": \"...\"}\n"
              f"Question: {question}")
    try:
        sql = json.loads(ask_llm(prompt, as_json=True)).get("sql", "")
    except Exception:
        sql = ""
    return check_sql(sql, view)


def numbers_ok(text, rows, question):
    """Every number in the AI's sentence must appear in the rows (or the question)."""
    allowed = {100.0}   # "per 100 g" is a unit, not a fact
    for r in rows:
        for v in r.values():
            for n in re.findall(r"\d+(?:\.\d+)?", str(v)):
                allowed.add(float(n))
    for n in re.findall(r"\d+(?:\.\d+)?", question):
        allowed.add(float(n))
    for n in re.findall(r"\d+(?:\.\d+)?", text.replace(",", "")):
        if not any(abs(float(n) - a) < 0.051 for a in allowed):
            return False
    return True


def safe_sentence(rows):
    """A correct sentence built only from row 1."""
    top = rows[0]
    keys = list(top.keys())
    rest = ", ".join(f"{k.lower().replace('_', ' ')} {top[k]}" for k in keys[1:])
    return f"The top result is {top[keys[0]]}" + (f", with {rest}." if rest else ".")


def rows_to_english(question, rows, view):
    facts = "\n".join(", ".join(f"{k.lower()}: {v}" for k, v in r.items()) for r in rows[:10])
    safe = safe_sentence(rows)
    try:
        text = ask_llm("Answer the question in one or two plain English sentences, using ONLY "
                       "the rows below. The rows are already sorted, so row 1 is the top result. "
                       "Quote names and numbers exactly as written. Never add facts.\n"
                       f"Question: {question}\nRows:\n{facts}\nAnswer:")
    except Exception:
        return safe
    if not text or "sorry" in text.lower() or not numbers_ok(text, rows, question):
        return safe
    # ranking views: the sentence must name the real top result
    if "DESC" in VIEWS[view][1]:
        first = str(list(rows[0].values())[0])
        if first.lower() not in text.lower():
            return safe
    return text


def answer(question):
    """Plain English -> SQL -> rows -> plain English."""
    view = route(question)
    if view == NONE:
        return {"text": NO_DATA_MSG}
    sql = question_to_sql(question, view)
    needed = [c.strip() for c in COLUMNS[view].split(",")]
    if (not sql or "ORDER BY" not in sql.upper()
            or not (re.search(r"(?i)SELECT\s+\*", sql) or all(c in sql.upper() for c in needed))):
        sql = default_sql(view)          # keep every column and the right order
    try:
        rows = run_select(sql)
    except oracledb.Error:
        sql = default_sql(view)
        rows = run_select(sql)
    if not rows:
        return {"text": NO_DATA_MSG}
    table = "\n".join(f"{i}. " + ", ".join(f"{k.lower()}: {v}" for k, v in r.items())
                      for i, r in enumerate(rows[:10], 1))
    return {"text": rows_to_english(question, rows, view), "sql": sql, "src": view, "rows": table}


ASK_PAGE = """
<!doctype html><html><head><meta charset="utf-8"><title>Ask the data</title>
<style>
 body{font-family:Segoe UI,Arial,sans-serif;background:#f4f7f4;margin:0}
 header{background:#2E7D32;color:#fff;padding:16px 28px}
 header h1{margin:0;font-size:22px} header p{margin:4px 0 0;opacity:.85}
 nav{margin-top:8px} nav a{color:#fff;font-weight:600}
 main{max-width:900px;margin:20px auto;background:#fff;border-radius:10px;box-shadow:0 1px 4px rgba(0,0,0,.08);display:flex;flex-direction:column;height:calc(100vh - 160px)}
 .bar{padding:10px 18px;border-bottom:1px solid #eee;font-size:13px;color:#555}
 .chat{flex:1;overflow-y:auto;padding:18px;display:flex;flex-direction:column;gap:12px}
 .q{align-self:flex-end;background:#DCEFFF;padding:10px 14px;border-radius:14px;max-width:70%}
 .a{align-self:flex-start;background:#F1F3F1;padding:12px 14px;border-radius:14px;max-width:88%}
 .lbl{font-size:12px;color:#2E7D32;font-weight:700;margin:6px 0 3px;text-transform:uppercase;letter-spacing:.5px}
 .sql{font-family:Consolas,monospace;font-size:13px;background:#1E2622;color:#BFE3C4;padding:8px 10px;border-radius:8px;white-space:pre-wrap}
 .ans{font-size:16px;line-height:1.45}
 .rows{font-family:Consolas,monospace;font-size:12.5px;color:#444;white-space:pre-wrap}
 form{display:flex;gap:8px;padding:14px;border-top:1px solid #eee}
 input{flex:1;padding:10px;border:1px solid #ccc;border-radius:8px;font-size:15px}
 button{padding:10px 18px;background:#2E7D32;color:#fff;border:0;border-radius:8px;font-size:15px;cursor:pointer}
 .clear{background:#888}
</style></head><body>
<header><h1>Food Product Safety &amp; Nutrition Monitoring</h1>
<p>Ask the data in plain English. The answer comes only from the database.</p>
<nav><a href="/">Actions</a> · <a href="/ask">Ask the data</a></nav></header>
<main>
 <div class="bar">Connected as FOOD_READER (SELECT on views only) · model {{model}}</div>
 <div class="chat" id="chat">
 {% for who, d in chat %}
  {% if who == 'q' %}<div class="q">{{d}}</div>
  {% else %}<div class="a"><div class="ans">{{d.text}}</div></div>{% endif %}
 {% endfor %}
 </div>
 <form method="post" onsubmit="document.getElementById('b').innerText='Thinking...'">
  <input name="q" placeholder="Type a question..." autofocus autocomplete="off">
  <button id="b" type="submit">Ask</button>
  <button class="clear" type="submit" name="clear" value="1">Clear</button>
 </form>
</main>
<script>var c=document.getElementById('chat');c.scrollTop=c.scrollHeight;</script>
</body></html>
"""


@app.route("/ask", methods=["GET", "POST"])
def ask_page():
    if request.method == "POST":
        if request.form.get("clear"):
            CHAT.clear()
        else:
            q = request.form.get("q", "").strip()
            if q:
                CHAT.append(("q", q))
                try:
                    d = answer(q)
                except requests.exceptions.ConnectionError:
                    d = {"text": "AI is not running: start Ollama and try again."}
                except oracledb.Error as e:
                    d = {"text": "Database error: " + str(e).splitlines()[0]}
                CHAT.append(("a", d))
        return redirect("/ask")
    return render_template_string(ASK_PAGE, chat=CHAT, model=MODEL)


if __name__ == "__main__":
    app.run(debug=False)