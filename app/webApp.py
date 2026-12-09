"""
web.py - RTS-IMDS website (Option A), plain Flask + HTML.
All rules and access checks live in PL/SQL. The page only sends the form to
pkg_officer.log_accident and shows PL/SQL's message: green if saved, red if a rule is broken.
Run:  python app/web.py   then open http://localhost:8501
"""
import os
import getpass
import datetime as dt
import oracledb
from flask import Flask, request, session, redirect, render_template_string

DB_PASSWORD = os.environ.get("RTS_DB_PASSWORD") or getpass.getpass("rts_imds password: ")
con = oracledb.connect(user="rts_imds", password=DB_PASSWORD, dsn="localhost:1521/XEPDB1")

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


# ---------- Page ----------
PAGE = """
<!doctype html>
<html><head><meta charset="utf-8"><title>RTS-IMDS</title>
<style>
  body   { margin:0; font-family: Segoe UI, Arial, sans-serif; background:#f4f5f7; color:#1d2433; }
  .bar   { background:#e3e6ea; padding:8px 16px; font-size:13px; display:flex; justify-content:space-between; }
  .bar select { font-size:13px; }
  .wrap  { display:flex; gap:28px; padding:28px 36px; }
  .card  { background:#fff; border:1px solid #dde1e6; padding:22px 28px; }
  h1     { font-size:20px; margin:0 0 18px; }
  .row   { display:flex; align-items:center; margin-bottom:12px; }
  .row label { width:150px; font-size:14px; }
  .row input, .row select { width:280px; padding:6px 8px; border:1px solid #9aa3ad; font-size:14px; }
  button { margin-left:150px; background:#1f2a44; color:#fff; border:0; padding:8px 22px;
           font-weight:600; border-radius:3px; cursor:pointer; }
  .msg   { width:360px; padding:12px 14px; font-size:14px; align-self:flex-start; margin-top:44px; }
  .err   { border:2px solid #c0392b; background:#fdecea; color:#a5281b; }
  .ok    { border:2px solid #2e7d32; background:#e8f5e9; color:#1b5e20; }
  .alert { margin-top:10px; font-size:13px; color:#7a4b00; }
</style></head>
<body>
  <div class="bar">
    <span>http://localhost:8501 &nbsp; <b>RTS-IMDS</b> &nbsp;|&nbsp; Logged in: {{ me[1] }} ({{ me[2] }}){% if me[3]=='N' %} INACTIVE{% endif %}</span>
    <form method="post" action="/login">
      Switch user:
      <select name="user_id" onchange="this.form.submit()">
        {% for u in users %}<option value="{{u[0]}}" {% if u[0]==me[0] %}selected{% endif %}>{{u[1]}} ({{u[2]}})</option>{% endfor %}
      </select>
    </form>
  </div>

  <div class="wrap">
    <div class="card">
      <h1>Log a road accident</h1>
      <form method="post" action="/">
        <div class="row"><label>Road segment</label>
          <select name="segment">{% for s in segments %}<option value="{{s[0]}}" {% if f.segment==s[0]|string %}selected{% endif %}>#{{s[0]}} {{s[1]}} - {{s[2]}}</option>{% endfor %}</select></div>
        <div class="row"><label>Time (HH:MI)</label><input name="time" value="{{ f.time or '23:40' }}"></div>
        <div class="row"><label>Day</label>
          <select name="day">{% for d in days %}<option {% if f.day==d %}selected{% endif %}>{{d}}</option>{% endfor %}</select></div>
        <div class="row"><label>Severity</label>
          <select name="severity">{% for s in ['SLIGHT','SERIOUS','FATAL'] %}<option {% if f.severity==s %}selected{% endif %}>{{s}}</option>{% endfor %}</select></div>
        <div class="row"><label>Casualties</label><input name="casualties" type="number" value="{{ f.casualties or 0 }}"></div>
        <div class="row"><label>Light</label>
          <select name="light">{% for x in lights %}<option {% if f.light==x %}selected{% endif %}>{{x}}</option>{% endfor %}</select></div>
        <div class="row"><label>Collision type</label>
          <select name="collision">{% for x in collisions %}<option {% if f.collision==x %}selected{% endif %}>{{x}}</option>{% endfor %}</select></div>
        <div class="row"><label>Report date</label><input name="reported" type="date" value="{{ f.reported or today }}"></div>
        <button type="submit">Submit</button>
      </form>
    </div>

    {% if msg %}
    <div class="msg {{ 'ok' if ok else 'err' }}">
      {{ msg }}
      {% for a in alerts %}<div class="alert">&#9888; {{a[0]}}: {{a[1]}}</div>{% endfor %}
    </div>
    {% endif %}
  </div>
</body></html>
"""


def page(ok=None, msg=None, alerts=(), form=None):
    users = rows("""SELECT u.user_id, u.username, r.role_name, u.is_active
                    FROM app_users u JOIN roles r ON r.role_id = u.role_id ORDER BY u.user_id""")
    uid = session.get("user_id", 2)                      # start as officer_jean
    me = next((u for u in users if u[0] == uid), users[0])
    segments = rows("""SELECT s.segment_id, a.area_name, s.junction_type
                       FROM road_segments s JOIN areas a ON a.area_id = s.area_id
                       ORDER BY s.accident_count DESC FETCH FIRST 40 ROWS ONLY""")
    return render_template_string(
        PAGE, users=users, me=me, segments=segments, ok=ok, msg=msg, alerts=alerts,
        f=form or {}, today=dt.date.today().isoformat(),
        days=["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"],
        lights=distinct("light_cond"), collisions=distinct("collision_type"))


@app.post("/login")
def login():
    session["user_id"] = int(request.form["user_id"])
    return redirect("/")


@app.get("/")
def home():
    return page()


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
    return page(ok, msg, alerts, form=f)


if __name__ == "__main__":
    app.run(port=8501, debug=False)