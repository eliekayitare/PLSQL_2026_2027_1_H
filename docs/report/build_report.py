"""Build docs/report/Umuganda_Report.docx from the rendered figures.

Run: cd py && uv run --no-project --with python-docx --with pillow python ../docs/report/build_report.py
"""
import json, pathlib, re
from docx import Document
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Inches, Pt, RGBColor
from PIL import Image

HERE = pathlib.Path(__file__).parent
IMG = HERE / "img"
ROOT = HERE.parent.parent
CHARTS = ROOT / "docs/charts"
CAP = HERE / "captures"


def cap(cid):
    return json.loads((CAP / f"{cid}.json").read_text())


# Numbers quoted in the text come from docs/answers.md (written by py/report.py)
# and the captures, so the report always agrees with the database it describes.
ANS = (ROOT / "docs/answers.md").read_text()


def ans(pattern):
    m = re.search(pattern, ANS, re.S)
    if not m:
        raise SystemExit(f"docs/answers.md no longer matches: {pattern}")
    return m.group(1) if m.re.groups == 1 else m.groups()


DRY, RAINY = ans(r"Completion was ([\d.]+)% in dry-season months and ([\d.]+)%")
MISS_PCT, STILL = ans(r"residents \(([\d.]+)%\) had at least one run of 3\+ misses; ([\d,]+) active")
SHORT_PCT, SHORT_WHERE = ans(r"\*\*Shortages are common\.\*\* ([\d.]+)% .*?most often in ([^.]+)\.")
TOP_MAT, TOP_N, LOW_N, LOW_MAT = ans(r"## Q4.*?\n\n!.*?\n\n(.+?) \(([\d,]+) sessions\).*?down to ([\d,]+) for ([^)]+)\)")
LOWEST, LOWEST_PCT = ans(r"In \w+ \d+ (\w+) was lowest \(([\d.]+)%\)")
TOOLS = ans(r"\| Not enough tools \| ([\d,]+)")

# Test results come from the saved runs.
EV = ROOT / "docs/evidence"
_tests = (EV / "tests.txt").read_text()
if "all tests passed" not in _tests or "FAIL" in _tests:
    raise SystemExit("docs/evidence/tests.txt is not a passing run")
N_TESTS = len(re.findall(r"PASS ", _tests))
N_CHECKS = sum(int(n) for n in re.findall(r"(\d+) checks", _tests))
KILLED, MUTANTS, EQUIV = re.search(r"(\d+)/(\d+) mutants killed, (\d+) equivalent",
                                   (EV / "mutation.txt").read_text()).groups()
_ask = (EV / "9_ask_your_system.txt").read_text()
RUSIZI = re.search(r"There are (\d+) residents still missing", _ask).group(1)
GICUMBI = re.search(r"\n(\w+) sector in Gicumbi", _ask).group(1)

_t = sorted(json.loads(f.read_text())["captured_at"] for f in CAP.glob("*.json"))
WHEN = f"{_t[0][:16]} to {_t[-1][11:16]} Kigali time"
LIVE = "live database, rendered from SQL*Plus output; capture time in the image footer"

doc = Document()
sec = doc.sections[0]
sec.page_height, sec.page_width = Cm(29.7), Cm(21.0)
for side in ("left_margin", "right_margin"):
    setattr(sec, side, Cm(2.0))
sec.top_margin, sec.bottom_margin = Cm(2.0), Cm(1.8)
USABLE_W = (21.0 - 4.0) / 2.54      # inches
MAX_H = 8.3                          # inches, leaves room for caption

st = doc.styles
st["Normal"].font.name = "Calibri"
st["Normal"].font.size = Pt(11)
st["Normal"].paragraph_format.space_after = Pt(6)
st["Normal"].paragraph_format.line_spacing = 1.1
for name, size in (("Heading 1", 16), ("Heading 2", 13), ("Title", 26)):
    st[name].font.name = "Calibri"
    st[name].font.size = Pt(size)
    st[name].font.color.rgb = RGBColor(0x1F, 0x2A, 0x44)
cs = st["Caption"]
cs.font.size = Pt(9)
cs.font.italic = True
cs.font.color.rgb = RGBColor(0x44, 0x4B, 0x55)

# footer page number
fp = sec.footer.paragraphs[0]
fp.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = fp.add_run()
for tag, text in (("begin", None), (None, "PAGE"), ("end", None)):
    if tag:
        e = OxmlElement("w:fldChar"); e.set(qn("w:fldCharType"), tag); r._r.append(e)
    else:
        e = OxmlElement("w:instrText"); e.set(qn("xml:space"), "preserve"); e.text = text; r._r.append(e)
r.font.size = Pt(9)

fig_no = 0
fig_list = []


def P(text, bold_lead=None, style=None):
    p = doc.add_paragraph(style=style)
    if bold_lead:
        p.add_run(bold_lead).bold = True
    add_inline(p, text)
    return p


def add_inline(p, text):
    """`code` spans in monospace."""
    parts = text.split("`")
    for i, t in enumerate(parts):
        if not t:
            continue
        run = p.add_run(t)
        if i % 2:
            run.font.name = "Consolas"
            run.font.size = Pt(9.5)


def bullets(items):
    for it in items:
        p = doc.add_paragraph(style="List Bullet")
        add_inline(p, it)


def figure(path, caption, max_w=USABLE_W):
    global fig_no
    fig_no += 1
    im = Image.open(path)
    w_in = max_w
    h_in = w_in * im.height / im.width
    if h_in > MAX_H:
        w_in = MAX_H * im.width / im.height
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.keep_with_next = True
    p.paragraph_format.space_after = Pt(2)
    p.add_run().add_picture(str(path), width=Inches(w_in))
    c = doc.add_paragraph(style="Caption")
    c.alignment = WD_ALIGN_PARAGRAPH.CENTER
    add_inline(c, f"Figure {fig_no} – {caption}")
    fig_list.append((fig_no, pathlib.Path(path).name, caption))
    return fig_no


def code_where(text):
    p = doc.add_paragraph()
    p.paragraph_format.left_indent = Cm(0.4)
    r = p.add_run("Where the code lives: ")
    r.bold = True
    r.font.color.rgb = RGBColor(0x1F, 0x2A, 0x44)
    add_inline(p, text)


def table(rows, widths=None, header=True):
    t = doc.add_table(rows=len(rows), cols=len(rows[0]))
    t.style = "Light Grid Accent 1"
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    for i, row in enumerate(rows):
        for j, val in enumerate(row):
            cell = t.cell(i, j)
            cell.text = ""
            add_inline(cell.paragraphs[0], str(val))
            for run in cell.paragraphs[0].runs:
                run.font.size = Pt(9.5)
                if i == 0 and header:
                    run.bold = True
            if widths:
                cell.width = Cm(widths[j])
    if widths:
        t.autofit = False
        grid = t._tbl.tblGrid
        for j, gc in enumerate(grid.findall(qn("w:gridCol"))):
            gc.set(qn("w:w"), str(int(widths[j] * 567)))
        for j, col in enumerate(t.columns):
            col.width = Cm(widths[j])
    doc.add_paragraph()
    return t


def page_break():
    doc.add_paragraph().add_run().add_break(WD_BREAK.PAGE)


# ------------------------------------------------------------------ title page
for _ in range(5):
    doc.add_paragraph()
t = doc.add_paragraph(style="Title")
t.alignment = WD_ALIGN_PARAGRAPH.CENTER
t.add_run("Umuganda QR Attendance and Reporting System")
p = doc.add_paragraph()
p.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = p.add_run("Project report · Oracle Database 23ai Free and PL/SQL")
r.font.size = Pt(14)
for _ in range(3):
    doc.add_paragraph()
for line in ("Student: Ange Monia Ikirezi", "Course: Database Development with PL/SQL", "Date: December 2026"):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.add_run(line).font.size = Pt(12)
for _ in range(4):
    doc.add_paragraph()
p = doc.add_paragraph()
p.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = p.add_run("All figures of query and procedure output were captured from the running database "
              f"({WHEN}) and drawn as images from the captured text. They are not screenshots of a GUI tool. "
              "Figures drawn from saved files, source code or existing charts say so in their captions.")
r.italic = True
r.font.size = Pt(9.5)
page_break()

# ------------------------------------------------------------------ contents
SECTIONS = [
    "0. Proposal",
    "1. Tables, keys and constraints",
    "2. Loading real data: staging, cleaning and the load report",
    "3. Business rules in PL/SQL",
    "4. Users, roles and access",
    "5. Automatic actions (triggers)",
    "6. History: who, what, when",
    "7. Answers, charts and findings",
    "8. Prediction: two methods compared",
    "9. Ask your system (AI over views only)",
    "10. Easy use: Option B console procedures",
    "11. PL/SQL features used",
    "12. Testing and invariants",
    "13. Limitations",
    "14. How to run",
    "Appendix: list of figures",
]
doc.add_heading("Contents", level=1)
for s_ in SECTIONS:
    p = doc.add_paragraph(s_)
    p.paragraph_format.space_after = Pt(3)
doc.add_paragraph()
P("Data note. The villages and places are real public data. Attendance, tasks, materials and "
  "challenges are simulated on top of the real villages, because individual attendance is not "
  "published. Every simulated row went through the same PL/SQL packages a user would call. Only "
  "the data-quality findings (the duplicate Munini/Umunini cell, and 92% of HOTOSM places having "
  "no name) are findings about real data.", bold_lead="")
page_break()

# ------------------------------------------------------------------ 0
doc.add_heading(SECTIONS[0], level=1)
P("Umuganda is Rwanda's monthly community work. Attendance is still often kept on paper and "
  "reports travel by word of mouth from village to cell, sector and district. The proposal is a "
  "database where each resident has a QR card. The village leader scans it at the session. Tasks, "
  "materials and problems are recorded, a report goes to the area officer, and officers see "
  "their own area. Four roles use it: resident, village leader, area officer (sector or "
  "district) and administrator.")
code_where("`docs/proposal.md` (source) and `docs/proposal.pdf`.")
figure(IMG / "f00_proposal.png", "The one-page proposal (`docs/proposal.pdf`, page 1, rendered to an image)", max_w=5.6)
page_break()

# ------------------------------------------------------------------ 1
c1 = cap("c01_tables")["parts"][0]["rows"]
tot = {r[0]: r[1] for r in cap("c02_fk")["parts"][1]["rows"]}
doc.add_heading(SECTIONS[1], level=1)
P(f"The schema has {len(c1)} application tables, all with a primary key. They are grouped in "
  "modules: geography (province to village), identity (users, residents, QR cards), sessions "
  "(sessions, attendance, tasks, materials, challenges), reports, alerts, history, forecast, "
  "staging and invariants. Across these tables there are "
  f"{tot['PRIMARY KEY']} primary keys, {tot['FOREIGN KEY']} foreign keys, {tot['UNIQUE']} unique "
  f"constraints and {tot['CHECK']} check constraints (NOT NULL checks are not counted).")
P("Figure [[f01_tables]] counts rows and constraints per table, straight from the data dictionary. Generator "
  "bookkeeping tables (`GEN_*`), the test suite's scratch table and the two external tables are "
  "left out. Figure [[f02_relations]] shows which table points to which, and the totals by constraint type.")
code_where("`sql/core/tables.sql`, `sql/geo/tables.sql`, `sql/identity/tables.sql`, "
           "`sql/sessions/tables.sql`, `sql/reports/tables.sql`; alert, history and forecast tables in "
           "`sql/automation/automation.sql`, `sql/history/history.sql`, `sql/forecast/forecast_pkg.sql`. "
           "Install order: `sql/install.sql`.")
figure(IMG / "f01_tables.png", f"Tables with live row counts and PK/FK/UNIQUE/CHECK counts, from USER_TABLES and USER_CONSTRAINTS ({LIVE})")
figure(IMG / "f02_relations.png", f"Foreign-key map (child table → parent tables) and constraint totals by type ({LIVE})")
page_break()

# ------------------------------------------------------------------ 2
c3 = cap("c03_ext")["parts"][2]["rows"][0]
doc.add_heading(SECTIONS[2], level=1)
P("Two public files are used. knowbee/rwanda (MIT) lists every province, district, sector, cell "
  "and village. HOTOSM Rwanda populated places (ODbL) gives named points with a district and "
  "sector. Oracle reads both CSV files through external tables (`ext_village`, `ext_place`). "
  "`geo_pkg` copies them into staging with BULK COLLECT and FORALL, cleans them, and builds the "
  "real geography tables.")
P("Nothing is thrown away. A rejected row is kept in `stg_reject` with its raw text and the "
  "reason. A changed value is kept in `stg_correction` with the old and new value. "
  "`EXEC geo_pkg.print_load_report` prints the totals.")
code_where("`sql/geo/staging.sql` (external tables, `geo_pkg`), raw files in `data/raw/`, "
           "extraction script `scripts/extract.ts`.")
figure(IMG / "f03_external.png", "SELECT on the external tables: raw province names such as \"East\", the "
       f"Munini/Umunini lines in Mahama, and the share of unnamed places ({LIVE})")
figure(IMG / "f04_load_report.png", f"Output of `EXEC geo_pkg.print_load_report` ({LIVE})", max_w=5.8)
figure(IMG / "f05_rejects.png", f"STG_REJECT grouped by reason, with one real example row per reason ({LIVE})")
figure(IMG / "f06_corrections.png", "STG_CORRECTION by kind, the single Munini cell left after folding, "
       f"and the final geography counts ({LIVE})")
P("Real-data findings from this step:", bold_lead="")
bullets([
    "One cell was listed twice. In Kirehe › Mahama the file has \"Munini\" (9 villages) and "
    "\"Umunini\" (1 village, Ihuriro). This is the same cell with the Kinyarwanda prefix U-. The "
    "loader folds the smaller one into the other and logs it, so there are 2,148 cells, the "
    "official count, instead of 2,149.",
    f"OpenStreetMap names few villages. {int(c3[2]):,} of {int(c3[0]):,} HOTOSM places "
    f"({c3[3]}%) have no name. Only 121 villages could be given coordinates. A map layer would "
    "need another source.",
    "Every one of the 14,837 village lines had a short province name (\"East\", \"Kigali\" and so "
    "on). Each was replaced by the official name and logged, which is why there are 14,839 "
    "corrections for 14,837 lines.",
])
page_break()

# ------------------------------------------------------------------ 3
doc.add_heading(SECTIONS[2 + 1], level=1)
P("Every rule is checked in PL/SQL, inside the package that does the action. Each rule has its "
  "own error code and message, defined once in `err_pkg`. The table below lists the six rules.")
table([
    ["#", "Rule", "Checked in", "Error"],
    ["1", "One scan per resident per session", "`session_pkg.scan_qr` + primary key", "-20015"],
    ["2", "Only that village's leader records attendance, tasks, materials, challenges", "`session_pkg.require_leader`", "-20003 / -20004"],
    ["3", "Attendance only while the session is open, on its date (Kigali time)", "`scan_qr`, `open_session`", "-20021 / -20022"],
    ["4", "Invalid, revoked or expired card, inactive resident or account is refused", "`scan_qr`, `sec_pkg`", "-20010…-20013, -20002"],
    ["5", "Materials used ≤ allocated", "`record_material` + check constraint", "-20030"],
    ["6", "Report needs a closed session, attendance, a task and materials; approved = frozen", "`report_pkg` + lock triggers", "-20040…-20042"],
], widths=[0.8, 8.0, 5.0, 3.2])
P("The figures below are the output of `sql/demo.sql`. It plays one Umuganda morning in a "
  "generated village and runs in dry-run mode: nothing is committed and it ends with ROLLBACK. "
  "Green `OK` lines are accepted actions. Red `NO` lines are rules refusing an action, with the "
  "rule's message. The output is split into four parts only to fit the page; it is one run.")
code_where("`sql/sessions/session_pkg.sql`, `sql/reports/report_pkg.sql`, "
           "`sql/identity/identity_pkg.sql`; codes and named exceptions in `sql/core/core_pkg.sql` (`err_pkg`).")
figure(IMG / "f07_demo_1.png", "`sql/demo.sql` part 1: planning a week early (cannot open yet), then scanning. "
       f"Refused: double scan, unknown card, officer trying to scan ({LIVE})", max_w=6.0)
figure(IMG / "f07_demo_2.png", "`sql/demo.sql` part 2: materials, closing and review. Refused: more used than "
       "allocated, report before closing, scan after closing, approval from outside the area, change "
       f"after approval ({LIVE})", max_w=6.0)
page_break()

# ------------------------------------------------------------------ 4
doc.add_heading(SECTIONS[4], level=1)
P("Every `app` procedure takes the acting account first. `sec_pkg.require_role` runs before "
  "anything else. It refuses an unknown account (-20001), an inactive account (-20002) and a "
  "role that may not do the action (-20003). `sec_pkg.require_village_scope` then refuses work "
  "outside the user's own village, sector or district (-20004).")
P("Every refusal is written to `audit_log` by `audit_pkg.deny` in an autonomous transaction. "
  "So the record stays even when the caller's work is rolled back. Figure [[f08_audit]] shows this: the "
  "denied rows from the dry-run demo and from the test suite (which runs inside savepoints and "
  "rolls back) are still in the log. Accounts shown as \"(id …)\" belong to test fixtures that "
  "were rolled back; only their audit rows remain. The inactive-account refusals come from "
  "the test suite, because every real account in the database is active.")
P("In the demo (Figures [[f07_demo_1]] and [[f07_demo_2]]) the area officer who tries to scan gets \"Not allowed for your "
  "role\", and an officer from another district who tries to approve gets \"Outside your area\".")
OFFICER_AREA = re.search(r"DISTRICT +(\w+)", cap("c09_dashboard")["output"]).group(1)
code_where("`sql/identity/sec_pkg.sql` (`require_role`, `require_village_scope`, `covers_village`), "
           "`sql/core/core_pkg.sql` (`audit_pkg`), `sql/analytics/views.sql` (`dashboard_pkg`).")
figure(IMG / "f08_audit.png", "AUDIT_LOG: denied actions grouped by rule, and the latest role, area and "
       f"inactive-account denials ({LIVE}; counts grow while the test suite runs)")
figure(IMG / "f09_dashboard.png", "`EXEC app.officer_dashboard('officer.d1', DATE '2026-11-01')`: a district "
       f"officer sees only their own district ({OFFICER_AREA}), down to village level ({LIVE})", max_w=5.8)
page_break()

# ------------------------------------------------------------------ 5
al = {(r[0], r[1]): r[2] for r in cap("c11_alerts")["parts"][0]["rows"]}
doc.add_heading(SECTIONS[5], level=1)
P("Five triggers act on their own, besides the history triggers:")
bullets([
    "`attendance_count_trg` keeps `umuganda_session.attended_count` up to date.",
    "`qr_code_expiry_trg` sets a new card's expiry date from the `QR_VALID_DAYS` setting.",
    "`material_shortage_trg` raises MATERIAL_SHORTAGE when less is allocated than requested.",
    "`session_closed_trg` (a compound trigger) raises LOW_TURNOUT under 60% and ABSENT_3_IN_A_ROW "
    "for each resident who has just missed a third session in a row.",
    "`report_rejected_trg` sends REPORT_REJECTED back to the village with the officer's reason.",
])
P("Lock triggers on sessions, attendance, tasks, materials, challenges and reports also block "
  "any change once a report is submitted or approved, even by direct SQL.")
code_where("`sql/automation/automation.sql` (five triggers, `alert_pkg`); lock triggers in "
           "`sql/reports/report_pkg.sql`.")
figure(IMG / "f10_triggers.png", f"USER_TRIGGERS: 19 triggers, all enabled ({LIVE})")
figure(IMG / "f11_alerts.png", f"Alerts raised automatically, by kind and status ({LIVE})")
P(f"The {al[('FORECAST_LOW','OPEN')]} open FORECAST_LOW alerts come from the latest forecast. Each refresh marks "
  "the earlier warnings as SEEN before it raises new ones, so a district never has two open warnings.")
figure(IMG / "f07_demo_3.png", "`sql/demo.sql` part 3: the leader's open alerts. The three alerts dated "
       "2027-01-30 were raised by triggers during the demo itself (shortage, absence, low turnout) "
       f"and were rolled back with it ({LIVE})", max_w=6.0)
page_break()

# ------------------------------------------------------------------ 6
hk = cap("c12_history")["row_key"]
doc.add_heading(SECTIONS[6], level=1)
P("Eight row triggers write to `change_history`. Each row holds the acting account (who), the "
  "table, key and old → new values (what), and a Kigali timestamp (when). They cover users, "
  "residents, QR cards, sessions, reports, materials, tasks and removed scans. Card tokens are "
  "never copied into history.")
code_where("`sql/history/history.sql` (`change_history`, `hist_pkg`, 8 triggers); "
           "`app.admin_history` in `sql/console/app_pkg.sql`.")
figure(IMG / "f12_history.png", f"CHANGE_HISTORY for report {hk}: submitted, sent back by the officer with a reason, "
       f"resubmitted, then approved ({LIVE})")
figure(IMG / "f07_demo_4.png", "`sql/demo.sql` part 4: `app.admin_history` for the demo's report and session, "
       f"and the resident's own attendance ({LIVE})", max_w=6.0)
page_break()

# ------------------------------------------------------------------ 7
doc.add_heading(SECTIONS[7], level=1)
P("Six questions are answered by views in `sql/analytics/views.sql` (for example "
  "`v_attendance_rate` with GROUP BY ROLLUP, and `v_missed_streak` with MATCH_RECOGNIZE). "
  "`EXEC app.answers('admin')` prints all six by district. A district officer gets the same six for "
  "their district by sector, and a sector officer for their sector by village "
  "(`docs/evidence/7_answers_by_role.txt`). The charts are drawn by `py/report.py` from the "
  "same views. These answers describe the simulated year, not real Rwandan behaviour.")
code_where("`sql/analytics/views.sql`, `app.answers` in `sql/console/app_pkg.sql`, charts and "
           "`docs/answers.md` from `py/report.py`.")
figure(IMG / "f16_answers_1.png", "`EXEC app.answers('admin')` part 1: start of Q1. The rest of Q1 is "
       f"marked as omitted in grey; the full text is saved in `docs/report/captures/c14_answers.json` ({LIVE})", max_w=5.8)
figure(IMG / "f16_answers_2.png", f"`EXEC app.answers('admin')` part 2: Q2 to Q6 ({LIVE})", max_w=6.0)
charts = [
    ("q1_attendance.png", "Q1 – monthly attendance rate (chart from `py/report.py`, simulated sessions)"),
    ("q2_streaks.png", "Q2 – residents with three or more missed sessions in a row (simulated)"),
    ("q3_tasks.png", "Q3 – planned tasks completed by district and month (simulated)"),
    ("q4_materials.png", "Q4 – materials used most and where shortages occur (simulated)"),
    ("q5_challenges.png", "Q5 – challenges reported most often (simulated)"),
]
for f, c_ in charts:
    figure(CHARTS / f, c_)
doc.add_heading("Findings", level=2)
P("From the real source data:", bold_lead="")
bullets([
    "One cell was listed twice (Munini / Umunini in Mahama, Kirehe). After folding there are "
    "2,148 cells, the official count.",
    "92% of HOTOSM places have no name, and 488 named ones match no village in their sector. "
    "Only 121 villages (0.8%) could be placed on a map.",
])
P("From the simulated sessions (they show what the system reports):", bold_lead="")
bullets([
    f"Rain costs work: task completion is {DRY}% in dry months and {RAINY}% in rainy months.",
    f"Long absence is common but specific: {MISS_PCT}% of residents had a run of 3+ misses and {STILL} are "
    "still in one. The system names them, so leaders can follow up person by person.",
    f"Shortages are common: {SHORT_PCT}% of material lines got less than requested, most often in "
    f"{SHORT_WHERE}.",
])
P(f"Note: the material ranking is narrow ({TOP_MAT} {TOP_N} sessions down to {LOW_MAT} {LOW_N}) because the "
  "simulation picks materials evenly. With real data this ranking would be the useful part.")
page_break()

# ------------------------------------------------------------------ 8
bt = cap("c16_backtest")["parts"][1]["rows"][0]
doc.add_heading(SECTIONS[8], level=1)
P("`forecast_pkg` predicts each district's attendance rate for next month with two methods: a "
  "linear trend and a 3-month moving average. Both are tested walk-forward: each past month is "
  "predicted only from the months before it, and the error is measured. In each district the "
  "method with the lower mean absolute error (MAE) is used. A district forecast under 70% "
  "raises a FORECAST_LOW alert for its officer.")
P(f"Over {bt[0]} districts the mean error was {bt[1]} points for the linear trend and {bt[2]} "
  f"points for the 3-month average. The linear trend won in {bt[3]} districts and the average in "
  f"{bt[4]}. {bt[5]} districts are forecast under 70%.")
code_where("`sql/forecast/forecast_pkg.sql`; `app.officer_forecast` in `sql/console/app_pkg.sql`.")
figure(IMG / "f17_forecast.png", "ATTENDANCE_FORECAST: both methods, both errors, the method used and the "
       f"expected attendees. Rows under 70% are shaded by the renderer, not by the database ({LIVE})")
figure(IMG / "f18_backtest.png", "FORECAST_BACKTEST for Nyarugenge (each month predicted from earlier months "
       f"only) and the summary over all districts ({LIVE})")
figure(IMG / "f19_forecast_alerts.png", f"The {al[('FORECAST_LOW','OPEN')]} open FORECAST_LOW alerts that warn officers ({LIVE})")
figure(CHARTS / "q6_forecast.png", "Q6 – forecast for next month by district (chart from `py/report.py`)")
P("The forecast was also recomputed independently in Python (`py/forecast_diff.py`): 120 numbers, "
  "largest difference 2.2e-16, no disagreements (`docs/evidence/8_forecast_and_answers.txt`).")
page_break()

# ------------------------------------------------------------------ 9
doc.add_heading(SECTIONS[9], level=1)
P("`py/ask.py` lets a user ask a question in normal words. A small local model (Ollama, "
  "qwen2.5-coder:3b) writes one SELECT. Python checks it: SELECT or WITH only, no forbidden words, "
  "and only the views granted to `UMUGANDA_AI`. It runs as `UMUGANDA_AI`, an account that can "
  "only read those views, inside `SET TRANSACTION READ ONLY`. The model then writes the answer from "
  "the returned rows only. No rows means \"no rows\", never a guess.")
code_where("`py/ask.py`, `py/ask_your_system.ipynb`; the read-only account in "
           "`sql/core/sys_setup.sql` and `sql/ai_grants.sql`.")
figure(IMG / "f22_notebook.png", "Outputs of `py/ask_your_system.ipynb`, rendered from the outputs saved in "
       "the notebook file", max_w=5.2)
P(f"Checked against the database, all four answers are right: {LOWEST} is lowest in Nov 2026 "
  f"({LOWEST_PCT}%), Rusizi has {RUSIZI} active residents still missing, \"Not enough tools\" has {TOOLS} reports, "
  f"and {GICUMBI} is the Gicumbi sector that was short most often. The queries and the cross-check are in "
  "`docs/evidence/9_ask_your_system.txt`. The two refusals work as designed.")
page_break()

# ------------------------------------------------------------------ 10
doc.add_heading(SECTIONS[10], level=1)
P("The system uses Option B: one console procedure per user action, in package `app`. A user "
  "turns on SERVEROUTPUT and calls the procedure for what they want to do. Each one prints `OK` "
  "and a short result, or `NO` and the reason.")
table([
    ["Role", "Procedures"],
    ["Administrator", "`admin_create_user`, `admin_set_active`, `admin_add_material`, `admin_load_report`, `admin_history`"],
    ["Village leader", "`leader_register_resident`, `leader_issue_card`, `leader_plan_session`, `leader_open_session`, `leader_scan`, `leader_add_task`, `leader_task_result`, `leader_record_material`, `leader_add_challenge`, `leader_close_session`, `leader_submit_report`"],
    ["Area officer", "`officer_pending_reports`, `officer_approve`, `officer_reject`, `officer_dashboard`, `officer_absentees`, `officer_forecast`"],
    ["Resident", "`resident_my_card`, `resident_my_attendance`, `resident_my_sessions`"],
    ["Everyone", "`my_alerts`, `answers`"],
], widths=[3.2, 13.8])
P("Figures [[f07_demo_1]], [[f07_demo_2]], [[f07_demo_3]] and [[f07_demo_4]] (the four parts of `sql/demo.sql`) show these procedures in use for "
  "every role, including refusals.")
code_where("`sql/console/app_pkg.sql` (package `app`), walk-through in `sql/demo.sql`.")
page_break()

# ------------------------------------------------------------------ 11
doc.add_heading(SECTIONS[11], level=1)
table([
    ["Feature", "Where", "Figure"],
    ["Procedures and functions", "`app.*` procedures; `session_pkg.scan_qr` is a function returning the resident id", "[[f07_demo_1]], [[f07_demo_2]], [[f15_code_exceptions]]"],
    ["Cursors", "explicit cursor `c_raw` with BULK COLLECT … LIMIT 2000 in `geo_pkg.load_villages`; cursor FOR loops in `app`; SYS_REFCURSOR in `portal_pkg`, `dashboard_pkg`", "[[f14_code_bulk]]"],
    ["Packages", "18 packages with bodies (one API per module, plus `gen_pkg` and `test_pkg`)", "[[f13_objects]]"],
    ["Triggers", "19: five automatic actions, six locks, eight history", "[[f10_triggers]]"],
    ["Custom exceptions", "`err_pkg.e_*` with PRAGMA EXCEPTION_INIT; caught by name in `app.leader_scan`", "[[f15_code_exceptions]]"],
    ["BULK COLLECT + FORALL", "staging load, verdicts and rejects in `geo_pkg`; backtest rows in `forecast_pkg`", "[[f13_objects]], [[f14_code_bulk]]"],
    ["Analytic SQL", "GROUP BY ROLLUP (`v_attendance_rate`), MATCH_RECOGNIZE (`v_missed_streak`)", "[[f16_answers_1]], [[f16_answers_2]]"],
    ["Autonomous transaction", "`audit_pkg.deny` keeps refusals after rollback", "[[f08_audit]]"],
], widths=[3.6, 11.4, 2.0])
figure(IMG / "f13_objects.png", "USER_OBJECTS by type (all valid), and per package the body length and the "
       f"lines using BULK COLLECT, FORALL and CURSOR, from USER_SOURCE ({LIVE})")
figure(IMG / "f14_code_bulk.png", "Code excerpt: `geo_pkg.load_villages` reads the external table with an "
       "explicit cursor, BULK COLLECT … LIMIT 2000, and writes with FORALL (rendered from "
       "`sql/geo/staging.sql`; one block of lines is skipped and marked)")
figure(IMG / "f15_code_exceptions.png", "Code excerpt: named exceptions bound to error codes in `err_pkg`, and "
       "`app.leader_scan` catching them by name (rendered from `sql/core/core_pkg.sql` and "
       "`sql/console/app_pkg.sql`)", max_w=6.0)
page_break()

# ------------------------------------------------------------------ 12
doc.add_heading(SECTIONS[12], level=1)
P("Four kinds of checks were used.")
bullets([
    "Invariants: 30 statements that must always be true of the data (for example \"every scan is "
    "on the session date\", \"an approved report never changes\", \"every refusal has a message\"). "
    "`inv_pkg` checks them and stores the result in `inv_result`. In the latest complete run all 30 "
    "hold (Figure [[f20_invariants]]).",
    "Corruption test: `tests/corruption.sql` breaks the data in one way per invariant and checks "
    "that the invariant notices. 27 of 27 corruptions were caught: 22 by the invariant firing and "
    "5 blocked earlier by a constraint or a lock trigger (Figure [[f21_corruption]]).",
    "Test suite: `./run.sh test` runs one test per rule (accepted and refused cases), roles and "
    "privacy, triggers, history, analytics and a random walk. Each test runs in a savepoint and "
    f"rolls back. All {N_TESTS} tests pass before the data is generated and again on the full database "
    f"({N_CHECKS} checks; `docs/evidence/tests.txt`).",
    "Mutation test: `tests/mutate.py` breaks one line of the rule code at a time and expects the test "
    f"suite to fail. {KILLED} of {MUTANTS} broken versions are caught (`docs/evidence/mutation.txt`). "
    f"{EQUIV} more changes nothing a user can see: without the duplicate-scan check, the primary key "
    "still refuses the second scan with the same message.",
])
figure(IMG / "f20_invariants.png", f"INV_RESULT for the latest complete invariant run: 30 of 30 hold ({LIVE})")
figure(IMG / "f21_corruption.png", "Corruption test result, rendered from the saved file "
       "`docs/evidence/corruption.txt`", max_w=6.0)
P("Bugs these checks found and that were fixed: a district officer could approve reports from "
  "any district (a NULL comparison in `sec_pkg.covers_village`); refreshing the forecast twice "
  "repeated every warning; the generator scanned a card after replacing it; a correction to a "
  "rejected report could be written to next month's session; a session left open past midnight could "
  "not be closed from the console; `app.answers` showed officers national figures; and it counted "
  "deactivated residents as still missing.")
page_break()

# ------------------------------------------------------------------ 13
doc.add_heading(SECTIONS[13], level=1)
bullets([
    "Attendance, tasks, materials and challenges are simulated on the real villages, one village "
    "per sector (416 villages). Findings about them describe the simulation, not real Rwandan "
    "behaviour.",
    "Only 121 villages have coordinates, because most OpenStreetMap places have no name.",
    "The forecast has twelve months of history and nine backtest months per district, so the "
    "errors (about 7 points) are rough.",
    "The assistant uses a small local model. It can write a query that answers a slightly "
    "different question, so it always shows its query and a user can check it.",
    "AUDIT_LOG also holds refusals made by the tests, because audit rows survive a rollback.",
    "Running `sql/demo.sql` leaves its refusal rows in AUDIT_LOG. This is by design (audit in an "
    "autonomous transaction) but means the demo is not fully free of side effects.",
    "There is no GUI login yet; users call the console procedures from SQL*Plus or SQL Developer. The "
    "procedures check what the named account may do, but they trust the name they are given, so a real "
    "deployment needs a login in front of them.",
])

# ------------------------------------------------------------------ 14
doc.add_heading(SECTIONS[14], level=1)
P("Requirements: Docker, uv for the Python parts, and optionally Ollama for the AI step.")
for line in [
    "`./run.sh all` – start Oracle in Docker, install, load the real data, test, generate the history and check invariants",
    "`scripts/evidence.sh` – write the saved outputs in `docs/evidence/` again",
    "`./run.sh sql` – open SQL*Plus as UMUGANDA",
    "`SET SERVEROUTPUT ON` then e.g. `EXEC app.answers('admin');` or `EXEC geo_pkg.print_load_report;`",
    "`@sql/demo.sql` – one Umuganda morning, every role, rolled back at the end",
    "`cd py && uv run report.py` – charts and `docs/answers.md`",
    "`cd py && uv run ask.py \"Which district had the lowest attendance last month?\"`",
    "Report: `cd py && uv run --no-project python ../docs/report/capture.py`, then `render.py` (with pillow) and `build_report.py` (with python-docx)",
]:
    p = doc.add_paragraph(style="List Bullet")
    add_inline(p, line)
page_break()

# ------------------------------------------------------------------ appendix
doc.add_heading(SECTIONS[15], level=1)
table([["Fig.", "Image file", "Caption"]] +
      [[str(n), f, c_.split(" (")[0]] for n, f, c_ in fig_list], widths=[1.1, 4.4, 11.5])

# resolve [[figure]] references
num = {pathlib.Path(f).stem: str(n) for n, f, _ in fig_list}
def fix(par):
    for run in par.runs:
        while "[[" in run.text:
            a = run.text.index("[["); b = run.text.index("]]", a)
            run.text = run.text[:a] + num[run.text[a + 2:b]] + run.text[b + 2:]
for par in doc.paragraphs:
    fix(par)
for t in doc.tables:
    for row in t.rows:
        for cell in row.cells:
            for par in cell.paragraphs:
                fix(par)

out = HERE / "Umuganda_Report.docx"
doc.save(out)
print("wrote", out, fig_no, "figures")
