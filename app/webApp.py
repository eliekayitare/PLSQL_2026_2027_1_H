
import os
import sys
import getpass
import datetime as dt
import oracledb
from flask import Flask, request, session, redirect, render_template_string

sys.path.append(os.path.dirname(__file__))
import ask as ai

DB_PASSWORD = os.environ.get("RTS_DB_PASSWORD") or getpass.getpass("rts_imds password: ")
AI_PASSWORD = os.environ.get("AI_DB_PASSWORD") or getpass.getpass("ai_reader password: ")

con = oracledb.connect(user="rts_imds", password=DB_PASSWORD, dsn="localhost:1521/XEPDB1")
ai_con = ai.connect(AI_PASSWORD)
ai_schema = ai.describe_views(ai_con)

app = Flask(__name__)
app.secret_key = os.urandom(16)


# ---------- Database helpers ----------
def rows(sql, **params):
    cur = con.cursor()
    cur.execute(sql, params)
    return cur.fetchall()


def read_output(cur):
    """Everything the procedure printed with DBMS_OUTPUT."""
    lines, line, status = [], cur.var(str), cur.var(int)
    while True:
        cur.callproc("dbms_output.get_line", (line, status))
        if status.getvalue() != 0:
            return " ".join(l or "" for l in lines)
        lines.append(line.getvalue())


def call(proc, **params):
    """Call a PL/SQL procedure. Returns (ok, message) - the message comes from PL/SQL."""
    cur = con.cursor()
    cur.callproc("dbms_output.enable", [None])
    try:
        cur.callproc(proc, keyword_parameters=params)
        return True, read_output(cur)
    except oracledb.DatabaseError as e:
        con.rollback()
        read_output(cur)
        return False, str(e).split("\n")[0]      # e.g. ORA-20011: A FATAL accident must ...


def distinct(col):
    return [r[0] for r in rows(f"SELECT DISTINCT {col} FROM accidents WHERE {col} IS NOT NULL ORDER BY 1")]


def users_and_me():
    users = rows("""SELECT u.user_id, u.username, r.role_name, u.is_active
                    FROM app_users u JOIN roles r ON r.role_id = u.role_id ORDER BY u.user_id""")
    uid = session.get("user_id", 2)                      # start as officer_jean
    me = next((u for u in users if u[0] == uid), users[0])
    return users, me


# ---------- Simple style ----------
STYLE = """
<style>
  body { margin:0; font:15px Arial, sans-serif; color:#222; background:#fff; }
  header { display:flex; align-items:center; gap:24px; padding:12px 30px; border-bottom:1px solid #ddd; }
  header b { font-size:17px; }
  header a { color:#555; text-decoration:none; }
  header a.on { color:#000; font-weight:bold; }
  header form { margin-left:auto; font-size:13px; color:#555; }
  main { padding:24px 30px; display:flex; gap:40px; align-items:flex-start; }
  h1 { font-size:20px; margin:0 0 16px; }
  .f { margin-bottom:12px; }
  .f label { display:inline-block; width:130px; }
  input, select { padding:5px; border:1px solid #bbb; border-radius:3px; font:14px Arial, sans-serif; width:260px; }
  button { padding:7px 18px; border:0; border-radius:3px; background:#2563a8; color:#fff; font:14px Arial, sans-serif; cursor:pointer; }
  .send { margin-left:134px; }
  .msg { width:340px; padding:10px 12px; border-radius:3px; margin-top:38px; }
  .ok  { background:#e7f5e9; color:#1e5e2a; }
  .err { background:#fbe9e9; color:#8a1f1f; }
  .msg ul { margin:6px 0 0 16px; padding:0; font-size:13px; }
  .qa { width:700px; }
  .q { font-weight:bold; margin-top:16px; }
  .a { margin-top:4px; }
  details { font-size:12px; color:#666; margin-top:4px; }
  pre { background:#f5f5f5; padding:8px; white-space:pre-wrap; }
  table { border-collapse:collapse; font-size:12px; }
  td, th { border:1px solid #ddd; padding:2px 6px; }
  .askbox { margin-top:20px; display:flex; gap:8px; }
  .askbox input { flex:1; width:auto; }
  .note { font-size:12px; color:#888; margin-top:16px; }
</style>
"""

HEAD = """
<header>
  <b>RTS-IMDS</b>
  <a href="/"    class="{{ 'on' if page=='log' }}">Report accident</a>
  <a href="/ask" class="{{ 'on' if page=='ask' }}">Ask</a>
  <form method="post" action="/login">
    <input type="hidden" name="back" value="{{ '/ask' if page=='ask' else '/' }}">
    User:
    <select name="user_id" onchange="this.form.submit()" style="width:auto">
      {% for u in users %}<option value="{{u[0]}}" {% if u[0]==me[0] %}selected{% endif %}>{{u[1]}} ({{u[2]|lower}}{% if u[3]=='N' %}, inactive{% endif %})</option>{% endfor %}
    </select>
  </form>
</header>
"""

# ---------- Page 1: Report accident ----------
LOG_PAGE = "<!doctype html><html><head><meta charset='utf-8'><title>RTS-IMDS</title>" + STYLE + "</head><body>" + HEAD + """
<main>
  <form method="post" action="/">
    <h1>Report an accident</h1>
    <div class="f"><label>Road segment</label>
      <select name="segment">{% for s in segments %}<option value="{{s[0]}}" {% if f.segment==s[0]|string %}selected{% endif %}>{{s[0]}} - {{s[1]}}, {{s[2]}}</option>{% endfor %}</select></div>
    <div class="f"><label>Time</label><input name="time" value="{{ f.time or '23:40' }}"></div>
    <div class="f"><label>Day</label>
      <select name="day">{% for d in days %}<option {% if f.day==d %}selected{% endif %}>{{d}}</option>{% endfor %}</select></div>
    <div class="f"><label>Severity</label>
      <select name="severity">{% for s in ['SLIGHT','SERIOUS','FATAL'] %}<option {% if f.severity==s %}selected{% endif %}>{{s}}</option>{% endfor %}</select></div>
    <div class="f"><label>Casualties</label><input name="casualties" type="number" value="{{ f.casualties or 0 }}"></div>
    <div class="f"><label>Light</label>
      <select name="light">{% for x in lights %}<option {% if f.light==x %}selected{% endif %}>{{x}}</option>{% endfor %}</select></div>
    <div class="f"><label>Collision</label>
      <select name="collision">{% for x in collisions %}<option {% if f.collision==x %}selected{% endif %}>{{x}}</option>{% endfor %}</select></div>
    <div class="f"><label>Report date</label><input name="reported" type="date" value="{{ f.reported or today }}"></div>
    <button type="submit" class="send">Submit</button>
  </form>

  {% if msg %}
  <div class="msg {{ 'ok' if ok else 'err' }}">
    {{ msg }}
    {% if alerts %}<ul>{% for a in alerts %}<li>{{a[1]}}</li>{% endfor %}</ul>{% endif %}
  </div>
  {% endif %}
</main>
</body></html>
"""

# ---------- Page 2: Ask ----------
ASK_PAGE = "<!doctype html><html><head><meta charset='utf-8'><title>RTS-IMDS - Ask</title>" + STYLE + "</head><body>" + HEAD + """
<main>
  <div class="qa">
    <h1>Ask about the accident data</h1>
    {% for h in history %}
      <div class="q">{{ h.q }}</div>
      <div class="a">{{ h.a }}</div>
      {% if h.sql %}
      <details><summary>Query used</summary><pre>{{ h.sql }}</pre>
        {% if h.cols %}<table><tr>{% for c in h.cols %}<th>{{c}}</th>{% endfor %}</tr>
          {% for r in h.rows %}<tr>{% for v in r %}<td>{{v}}</td>{% endfor %}</tr>{% endfor %}</table>{% endif %}
      </details>
      {% endif %}
    {% endfor %}
    <form method="post" action="/ask" class="askbox">
      <input name="question" placeholder="e.g. Which area had the most fatal accidents?" autofocus>
      <button type="submit">Ask</button>
    </form>
    <div class="note">Answers use only this system's data (read-only). Model: {{ engine }}.</div>
  </div>
</main>
</body></html>
"""


# ---------- Routes ----------
@app.post("/login")
def login():
    session["user_id"] = int(request.form["user_id"])
    return redirect(request.form.get("back", "/"))


def log_page(ok=None, msg=None, alerts=(), form=None):
    users, me = users_and_me()
    segments = rows("""SELECT s.segment_id, a.area_name, s.junction_type
                       FROM road_segments s JOIN areas a ON a.area_id = s.area_id
                       ORDER BY s.accident_count DESC FETCH FIRST 40 ROWS ONLY""")
    return render_template_string(
        LOG_PAGE, page="log", users=users, me=me, segments=segments, ok=ok, msg=msg, alerts=alerts,
        f=form or {}, today=dt.date.today().isoformat(),
        days=["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"],
        lights=distinct("light_cond"), collisions=distinct("collision_type"))


@app.get("/")
def home():
    return log_page()


@app.post("/")
def submit():
    f = request.form
    uid = session.get("user_id", 2)
    try:
        casualties = int(f["casualties"])
    except ValueError:
        casualties = -1                                   # let PL/SQL reject it with its own message
    ok, msg = call("pkg_officer.log_accident",
                   p_user_id=uid, p_segment_id=int(f["segment"]), p_time=f["time"], p_day=f["day"],
                   p_severity=f["severity"], p_casualties=casualties, p_light=f["light"],
                   p_collision=f["collision"],
                   p_reported_at=dt.datetime.combine(dt.date.fromisoformat(f["reported"]), dt.datetime.now().time()))
    alerts = []
    if ok:
        alerts = rows("""SELECT alert_type, message FROM accident_alerts
                         WHERE accident_id = (SELECT MAX(accident_id) FROM accidents WHERE reported_by = :u)""", u=uid)
    return log_page(ok, msg, alerts, form=f)


@app.route("/ask", methods=["GET", "POST"])
def ask_page():
    users, me = users_and_me()
    history = session.get("history", [])
    if request.method == "POST" and request.form.get("question", "").strip():
        question = request.form["question"].strip()
        try:
            r = ai.ask(ai_con, question, ai_schema)
            rows_df = r.get("rows")
            has_rows = rows_df is not None and not rows_df.empty
            history.append({"q": question, "a": r["answer"], "sql": r["sql"],
                            "cols": list(rows_df.columns) if has_rows else [],
                            "rows": rows_df.head(10).astype(str).values.tolist() if has_rows else []})
        except Exception as e:
            history.append({"q": question, "a": f"Not available right now ({e}).",
                            "sql": None, "cols": [], "rows": []})
        session["history"] = history[-6:]                 # keep the last 6 questions
        return redirect("/ask")
    return render_template_string(ASK_PAGE, page="ask", users=users, me=me,
                                  history=history, engine=ai.ENGINE)


if __name__ == "__main__":
    app.run(port=8501, debug=False)