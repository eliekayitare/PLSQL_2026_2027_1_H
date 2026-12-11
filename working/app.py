# app.py - simple website for the Food Product Safety and Nutrition Monitoring System
# The website has NO business rules. Every action calls a PL/SQL procedure,
# which checks the user's role and active status and prints the result.
# Run:  py app.py   then open  http://localhost:5000

import oracledb
from flask import Flask, request, render_template_string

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


def run_plsql(call, binds):
    """Runs one PL/SQL call and returns what it printed with DBMS_OUTPUT."""
    with oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DSN) as con:
        cur = con.cursor()
        cur.callproc("dbms_output.enable", [None])
        cur.execute(f"BEGIN {call}; END;", binds)
        lines, line, status = [], cur.var(str), cur.var(int)
        while True:
            cur.callproc("dbms_output.get_line", (line, status))
            if status.getvalue() != 0:
                break
            lines.append(line.getvalue() or "")
        return "\n".join(lines) or "(no output)"


def open_alerts():
    """Small list of open alerts so the inspector can pick an ID."""
    with oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DSN) as con:
        cur = con.cursor()
        cur.execute("""SELECT a.alert_id, a.alert_type, p.barcode, SUBSTR(p.product_name,1,40)
                       FROM alerts a JOIN products p ON p.product_id = a.product_id
                       WHERE a.status = 'OPEN' ORDER BY a.alert_id FETCH FIRST 8 ROWS ONLY""")
        return cur.fetchall()


PAGE = """
<!doctype html><html><head><meta charset="utf-8">
<title>Food Safety System</title>
<style>
 body{font-family:Segoe UI,Arial,sans-serif;background:#f4f7f4;margin:0}
 header{background:#2E7D32;color:#fff;padding:16px 28px}
 header h1{margin:0;font-size:22px} header p{margin:4px 0 0;opacity:.85}
 main{max-width:980px;margin:24px auto;display:grid;grid-template-columns:380px 1fr;gap:20px}
 .card{background:#fff;border-radius:10px;padding:18px;box-shadow:0 1px 4px rgba(0,0,0,.08)}
 label{display:block;font-size:13px;color:#444;margin:10px 0 4px}
 input,select{width:100%;padding:8px;border:1px solid #ccc;border-radius:6px;box-sizing:border-box}
 button{margin-top:14px;width:100%;padding:10px;background:#2E7D32;color:#fff;border:0;border-radius:6px;font-size:15px;cursor:pointer}
 pre{background:#1e1e1e;color:#e8f5e9;padding:14px;border-radius:8px;white-space:pre-wrap;min-height:120px}
 .err{color:#ffab91} table{width:100%;border-collapse:collapse;font-size:13px}
 td,th{padding:5px;border-bottom:1px solid #eee;text-align:left}
 .hidden{display:none}
</style></head><body>
<header><h1>Food Product Safety &amp; Nutrition Monitoring</h1>
<p>Every action runs a PL/SQL procedure that checks your role and account first.</p></header>
<main>
<form class="card" method="post">
 <label>Logged in as</label>
 <select name="user">{% for u in users %}<option {% if u==f.user %}selected{% endif %}>{{u}}</option>{% endfor %}</select>
 <label>Action</label>
 <select name="action" id="action" onchange="show()">
 {% for k,a in actions.items() %}<option value="{{k}}" {% if k==f.action %}selected{% endif %}>{{a[0]}}</option>{% endfor %}</select>
 <div data-f="barcode"><label>Barcode</label><input name="barcode" value="{{f.barcode or ''}}" placeholder="e.g. 6001068587209"></div>
 <div data-f="alert_id"><label>Alert ID</label><input name="alert_id" value="{{f.alert_id or ''}}"></div>
 <div data-f="note"><label>Note</label><input name="note" value="{{f.note or ''}}"></div>
 <div data-f="nutrient"><label>Nutrient</label><select name="nutrient"><option>SUGAR</option><option>SALT</option><option>FAT</option></select></div>
 <div data-f="value"><label>New limit (g per 100 g)</label><input name="value" value="{{f.value or ''}}"></div>
 <div data-f="target"><label>Username to change</label><input name="target" value="{{f.target or ''}}"></div>
 <div data-f="active"><label>Active</label><select name="active"><option value="Y">Y (active)</option><option value="N">N (inactive)</option></select></div>
 <button type="submit">Run</button>
</form>
<div>
 <div class="card"><b>Result</b>
 <pre>{% for l in result.split('\\n') %}<span class="{{ 'err' if l.startswith('ERROR') else '' }}">{{l}}</span>
{% endfor %}</pre></div>
 <div class="card" style="margin-top:20px"><b>Open alerts (first 8)</b>
 <table><tr><th>ID</th><th>Type</th><th>Barcode</th><th>Product</th></tr>
 {% for r in alerts %}<tr><td>{{r[0]}}</td><td>{{r[1]}}</td><td>{{r[2]}}</td><td>{{r[3]}}</td></tr>{% endfor %}</table></div>
</div></main>
<script>
const need = {{ needs|tojson }};
function show(){ const a=document.getElementById('action').value;
 document.querySelectorAll('[data-f]').forEach(d=>d.classList.toggle('hidden', !need[a].includes(d.dataset.f))); }
show();
</script></body></html>
"""


@app.route("/", methods=["GET", "POST"])
def home():
    f = request.form
    result = "Choose a user and an action, then click Run."
    if request.method == "POST":
        _, call, fields = ACTIONS[f["action"]]
        binds = {"u": f["user"]}
        for name in fields:
            val = f.get(name, "").strip() or None
            if name in ("alert_id", "value") and val is not None:
                try:
                    val = float(val)
                except ValueError:
                    val = None
            binds[name] = val
        try:
            result = run_plsql(call, binds)
        except oracledb.Error as e:
            result = "ERROR: " + str(e).splitlines()[0]
    try:
        alerts = open_alerts()
    except oracledb.Error:
        alerts = []
    needs = {k: a[2] for k, a in ACTIONS.items()}
    return render_template_string(PAGE, users=USERS, actions=ACTIONS, f=f,
                                  result=result, alerts=alerts, needs=needs)


if __name__ == "__main__":
    app.run(debug=False)