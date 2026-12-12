"""Render captured database output (captures/*.json) and source excerpts as
worksheet-style PNGs in img/. Nothing here changes a value: grids and text are
drawn exactly as captured; any omitted lines are marked in grey italics.

Run: cd py && uv run --with pillow python ../docs/report/render.py
"""
import json, os, re, pathlib, textwrap
from PIL import Image, ImageDraw, ImageFont

HERE = pathlib.Path(__file__).parent
CAP = HERE / "captures"
IMG = HERE / "img"
ROOT = HERE.parent.parent
IMG.mkdir(exist_ok=True)

S = 2  # supersampling
FD = os.environ.get("DEJAVU_DIR", "/usr/share/fonts/truetype/dejavu") + "/"
MONO = ImageFont.truetype(FD + "DejaVuSansMono.ttf", 13 * S)
MONO_B = ImageFont.truetype(FD + "DejaVuSansMono-Bold.ttf", 13 * S)
MONO_I = ImageFont.truetype(FD + "DejaVuSansMono-Oblique.ttf", 13 * S)
SANS = ImageFont.truetype(FD + "DejaVuSans.ttf", 12 * S)
SANS_B = ImageFont.truetype(FD + "DejaVuSans-Bold.ttf", 12 * S)
SANS_S = ImageFont.truetype(FD + "DejaVuSans.ttf", 11 * S)
CELL = ImageFont.truetype(FD + "DejaVuSansCondensed.ttf", 12 * S)
CELL_B = ImageFont.truetype(FD + "DejaVuSansCondensed-Bold.ttf", 12 * S)

C = dict(bg="#f3f4f6", win="#ffffff", border="#c9ced6", title="#e6e9ee", text="#1f2328",
         muted="#6b7280", gutter="#f7f8fa", gutnum="#9aa1ab", kw="#1d4ed8", str="#a16207",
         com="#6b7280", num="#047857", head="#eef1f5", alt="#f8fafc", grid="#dde1e7",
         tab="#ffffff", tabline="#2563eb", ok="#047857", no="#b91c1c")

LH = 19 * S       # mono line height
CH = 20 * S       # cell line height
PAD = 10 * S
MAXW = 1060 * S   # target content width

KW = set("""SELECT FROM WHERE AND OR NOT IN JOIN LEFT ON GROUP BY ORDER HAVING AS CASE WHEN THEN ELSE END
COUNT SUM MIN MAX AVG ROUND ABS NVL DECODE LIKE ESCAPE FETCH FIRST ROWS ONLY DISTINCT WITHIN LISTAGG
OVER PARTITION ROW_NUMBER EXISTS DESC ASC NULL IS EXEC SET SERVEROUTPUT SIZE UNLIMITED DUAL
TO_NUMBER XMLCAST XMLQUERY PASSING RETURNING CONTENT VARCHAR2 UPPER BETWEEN
PROCEDURE FUNCTION BEGIN LOOP EXIT FORALL BULK COLLECT INTO LIMIT OPEN CLOSE CURSOR TYPE TABLE OF
NUMBER INSERT VALUES UPDATE DELETE IF ELSIF EXCEPTION PRAGMA EXCEPTION_INIT RAISE RETURN IS
OTHERS FOR CONSTANT PLS_INTEGER BOOLEAN TRUE FALSE ROWTYPE COUNT EXTEND""".split())


def tw(font, s):
    return font.getlength(s)


def tokens(line, lang="sql"):
    """Split a line into (text, colour) runs for light syntax colouring."""
    out = []
    i = line.find("--")
    code, com = (line, "") if i < 0 or line[:i].count("'") % 2 else (line[:i], line[i:])
    for m in re.finditer(r"('[^']*'?|\"[^\"]*\"?)|(\b\d+(?:\.\d+)?\b)|([A-Za-z_][A-Za-z0-9_$#]*)|(\s+)|(.)", code):
        t = m.group(0)
        if m.group(1):
            out.append((t, C["str"]))
        elif m.group(2):
            out.append((t, C["num"]))
        elif m.group(3) and t.upper() in KW:
            out.append((t, C["kw"]))
        else:
            out.append((t, C["text"]))
    if com:
        out.append((com, C["com"]))
    return out


class Canvas:
    """Accumulates blocks vertically, then composes the final image."""

    def __init__(self, title):
        self.title = title
        self.blocks = []  # (height, width, draw_fn)

    def add(self, h, w, fn):
        self.blocks.append((h, w, fn))

    def save(self, name):
        width = max(w for _, w, _ in self.blocks) + 4 * S
        width = max(width, 720 * S)
        titleh = 30 * S
        total = titleh + sum(h for h, _, _ in self.blocks) + 2
        m = 14 * S
        img = Image.new("RGB", (width + 2 * m, total + 2 * m), C["bg"])
        d = ImageDraw.Draw(img)
        x0, y0 = m, m
        d.rectangle([x0, y0, x0 + width, y0 + total], fill=C["win"], outline=C["border"], width=S)
        d.rectangle([x0 + S, y0 + S, x0 + width - S, y0 + titleh], fill=C["title"])
        for k, col in enumerate(["#d1d5db", "#d1d5db", "#d1d5db"]):
            d.ellipse([x0 + (10 + 16 * k) * S, y0 + 10 * S, x0 + (20 + 16 * k) * S, y0 + 20 * S], fill=col)
        d.text((x0 + 64 * S, y0 + 8 * S), self.title, font=SANS, fill=C["text"])
        y = y0 + titleh + 1
        for h, _, fn in self.blocks:
            fn(d, x0 + S, y, width - 2 * S)
            y += h
        img = img.resize((img.width // S * 1, img.height // S * 1), Image.LANCZOS) if False else img
        img.save(IMG / f"{name}.png", optimize=True)
        print("wrote", name, img.size)


def code_pane(cv, text, lang="sql", start=1, numbered=True, label=None, marks=None):
    lines = text.split("\n")
    gut = (tw(MONO, str(start + len(lines))) + 16 * S) if numbered else 0
    w = int(gut + max(tw(MONO, l) for l in lines) + 2 * PAD)
    lab_h = 24 * S if label else 0
    h = len(lines) * LH + 2 * PAD + lab_h
    marks = marks or {}

    def fn(d, x, y, width):
        if label:
            d.rectangle([x, y, x + width, y + lab_h], fill=C["head"])
            d.text((x + PAD, y + 5 * S), label, font=SANS_S, fill=C["muted"])
        yy = y + lab_h
        if numbered:
            d.rectangle([x, yy, x + gut - 4 * S, yy + h - lab_h], fill=C["gutter"])
        for k, line in enumerate(lines):
            ly = yy + PAD + k * LH
            ln = start + k
            if numbered:
                if isinstance(marks.get(k), str):  # a gap marker line
                    pass
                else:
                    num = str(ln if not marks else marks.get(k, ln))
                    d.text((x + gut - 10 * S - tw(MONO, num), ly), num, font=MONO, fill=C["gutnum"])
            cx = x + gut + PAD - (4 * S if numbered else 0)
            if isinstance(marks.get(k), str):
                d.text((cx, ly), marks[k], font=MONO_I, fill=C["muted"])
                continue
            for t, col in tokens(line, lang):
                d.text((cx, ly), t, font=MONO, fill=col)
                cx += tw(MONO, t)
        d.line([x, y + h - S, x + width, y + h - S], fill=C["border"], width=S)
    cv.add(h, w, fn)


def tab_bar(cv, label, extra=""):
    h = 28 * S

    def fn(d, x, y, width):
        d.rectangle([x, y, x + width, y + h], fill=C["head"])
        tw_ = tw(SANS_B, label) + 28 * S
        d.rectangle([x + 8 * S, y + 4 * S, x + 8 * S + tw_, y + h], fill=C["tab"], outline=C["border"], width=S)
        d.line([x + 8 * S, y + 4 * S, x + 8 * S + tw_, y + 4 * S], fill=C["tabline"], width=2 * S)
        d.text((x + 22 * S, y + 9 * S), label, font=SANS_B, fill=C["text"])
        if extra:
            d.text((x + width - tw(SANS_S, extra) - 12 * S, y + 9 * S), extra, font=SANS_S, fill=C["muted"])
    cv.add(h, 300 * S, fn)


def wrap_cell(s, width_px, font):
    if tw(font, s) <= width_px:
        return [s]
    words = re.split(r"(?<=[ ,;/])", s)
    lines, cur = [], ""
    for wd in words:
        if tw(font, cur + wd) <= width_px:
            cur += wd
        else:
            if cur:
                lines.append(cur)
            while tw(font, wd) > width_px:  # hard split long tokens
                n = max(1, int(len(wd) * width_px / tw(font, wd)) - 1)
                lines.append(wd[:n]); wd = wd[n:]
            cur = wd
    if cur:
        lines.append(cur)
    return [l.rstrip() for l in lines]


def grid(cv, cols, rows, numeric=None, highlight=None, maxw=MAXW):
    numeric = numeric if numeric is not None else [
        all(re.fullmatch(r"-?[\d.]+", r[i] or "0") for r in rows) and rows != [] for i in range(len(cols))]
    rn_w = tw(CELL, str(len(rows))) + 16 * S
    cp = 9 * S
    nat = [max([tw(CELL_B, c)] + [tw(CELL, r[i]) for r in rows]) + 2 * cp for i, c in enumerate(cols)]
    widths = nat[:]
    while rn_w + sum(widths) > maxw:
        i = max(range(len(widths)), key=lambda k: widths[k])
        if widths[i] <= 120 * S:
            break
        widths[i] -= 10 * S
    wrapped = [[wrap_cell(r[i], widths[i] - 2 * cp, CELL) for i in range(len(cols))] for r in rows]
    heads = [wrap_cell(c, widths[i] - 2 * cp, CELL_B) for i, c in enumerate(cols)]
    hh = max(len(h) for h in heads) * CH + 8 * S
    rh = [max(len(c) for c in r) * CH + 6 * S for r in wrapped]
    h = hh + sum(rh) + 2 * S
    w = int(rn_w + sum(widths)) + 2 * S

    def fn(d, x, y, width):
        d.rectangle([x, y, x + w, y + hh], fill=C["head"])
        cx = x + rn_w
        for i, hd in enumerate(heads):
            for k, line in enumerate(hd):
                d.text((cx + cp, y + 4 * S + k * CH), line, font=CELL_B, fill=C["text"])
            cx += widths[i]
        yy = y + hh
        for r, (cells, hgt) in enumerate(zip(wrapped, rh)):
            if r % 2:
                d.rectangle([x, yy, x + w, yy + hgt], fill=C["alt"])
            if highlight and highlight(rows[r]):
                d.rectangle([x, yy, x + w, yy + hgt], fill="#fef3c7")
            d.text((x + rn_w - 8 * S - tw(CELL, str(r + 1)), yy + 3 * S), str(r + 1), font=CELL, fill=C["gutnum"])
            cx = x + rn_w
            for i, lines in enumerate(cells):
                for k, line in enumerate(lines):
                    tx = cx + widths[i] - cp - tw(CELL, line) if numeric[i] else cx + cp
                    d.text((tx, yy + 3 * S + k * CH), line, font=CELL, fill=C["text"])
                cx += widths[i]
            d.line([x, yy + hgt, x + w, yy + hgt], fill=C["grid"], width=1)
            yy += hgt
        cx = x + rn_w
        for wd in widths:
            d.line([cx, y, cx, y + h - 2 * S], fill=C["grid"], width=1)
            cx += wd
        d.line([x, y + h - S, x + width, y + h - S], fill=C["border"], width=S)
    cv.add(h, w, fn)


def text_pane(cv, lines, colour_ok_no=False):
    """lines: list of str, or ('omit', message) tuples drawn in grey italics."""
    def L(l):
        return l if isinstance(l, str) else l[1]
    w = int(max(tw(MONO, L(l).expandtabs(8)) for l in lines) + 2 * PAD)
    h = len(lines) * LH + 2 * PAD

    def fn(d, x, y, width):
        for k, l in enumerate(lines):
            ly = y + PAD + k * LH
            if not isinstance(l, str):
                d.text((x + PAD, ly), l[1], font=MONO_I, fill=C["muted"])
                continue
            l = l.expandtabs(8)
            col = C["text"]
            font = MONO
            prev = lines[k - 1] if k else ""
            if colour_ok_no and l.startswith("OK  "):
                col = C["ok"]
            elif colour_ok_no and l.startswith("NO  "):
                col = C["no"]
            elif colour_ok_no and isinstance(prev, str) and len(prev) >= 70 and prev[:4] in ("OK  ", "NO  ") and l.strip():
                col = C["ok"] if prev.startswith("OK") else C["no"]  # SQL*Plus wrapped this line at 80 chars
            elif l.startswith(("---", "=====")):
                font = MONO_B
            d.text((x + PAD, ly), l, font=font, fill=col)
    cv.add(h, w, fn)


def status(cv, msg):
    h = 22 * S

    def fn(d, x, y, width):
        d.rectangle([x, y, x + width, y + h], fill=C["head"])
        d.text((x + PAD, y + 4 * S), msg, font=SANS_S, fill=C["muted"])
    cv.add(h, 200 * S, fn)


def load(cid):
    return json.loads((CAP / f"{cid}.json").read_text())


WIN = "Worksheet  ·  umuganda@//localhost/FREEPDB1"


def grid_fig(name, cid, **kw):
    cap = load(cid)
    cv = Canvas(WIN)
    for i, p in enumerate(cap["parts"]):
        code_pane(cv, p["sql"])
        lab = "Query Result" + (f" {i + 1}" if len(cap["parts"]) > 1 else "")
        tab_bar(cv, lab, f"{len(p['rows'])} row(s) fetched")
        grid(cv, p["columns"], p["rows"], **kw.get("grid_kw", {}).get(i, {}))
    status(cv, f"Captured from the live database at {cap['captured_at']}")
    cv.save(name)


def text_fig(name, sql, lines, captured_at, ok_no=False, label="Script Output", note=None):
    cv = Canvas(WIN)
    code_pane(cv, sql)
    tab_bar(cv, label, note or "")
    text_pane(cv, lines, colour_ok_no=ok_no)
    status(cv, f"Captured from the live database at {captured_at}" if captured_at else "Rendered from a saved file")
    cv.save(name)


# ---------------------------------------------------------------- figures
def main():
    grid_fig("f01_tables", "c01_tables")
    grid_fig("f02_relations", "c02_fk")
    grid_fig("f03_external", "c03_ext")

    c = load("c04_load_report")
    text_fig("f04_load_report", c["sql"], c["output"].split("\n"), c["captured_at"])
    grid_fig("f05_rejects", "c05_rejects")
    grid_fig("f06_corrections", "c06_corrections")

    # demo.sql split into its sections
    c = load("c07_demo")
    out = c["output"].split("\n")
    idx = [i for i, l in enumerate(out) if l.startswith("--- ")]
    sections = [(0, idx[2]), (idx[2], idx[4]), (idx[4], None)]
    # section 3 (resident, alerts, history) is long: split alerts from history
    hist = next(i for i, l in enumerate(out) if l.startswith("History of SESSION_REPORT"))
    sections = [(0, idx[2]), (idx[2], idx[4]), (idx[4], hist), (hist, None)]
    for k, (a, b) in enumerate(sections, 1):
        part = [l for l in out[a:b]]
        while part and not part[-1].strip():
            part.pop()
        while part and not part[0].strip():
            part.pop(0)
        if k > 1:
            part = [("omit", f"(continued: part {k} of 4 of the same run)")] + part
        text_fig(f"f07_demo_{k}", "@sql/demo.sql      -- dry run: app.set_dry_run(TRUE) ... ROLLBACK",
                 part, c["captured_at"], ok_no=True, note=f"part {k} of 4")

    grid_fig("f08_audit", "c08_audit")
    c = load("c09_dashboard")
    text_fig("f09_dashboard", c["sql"], c["output"].split("\n"), c["captured_at"])
    grid_fig("f10_triggers", "c10_triggers")
    grid_fig("f11_alerts", "c11_alerts")
    grid_fig("f12_history", "c12_history")
    grid_fig("f13_objects", "c13_objects")

    # source excerpts (from the files in sql/)
    src = (ROOT / "sql/geo/staging.sql").read_text().split("\n")
    a = src[192:222]
    b = src[262:271]
    lines = a + ["…"] + b
    marks = {i: 193 + i for i in range(len(a))}
    marks[len(a)] = "      … lines 223-262: correction log and per-row checks (not shown) …"
    marks.update({len(a) + 1 + i: 263 + i for i in range(len(b))})
    cv = Canvas("sql/geo/staging.sql  ·  geo_pkg.load_villages")
    code_pane(cv, "\n".join(lines), start=193, label="Source excerpt (file in the project; same code as USER_SOURCE)", marks=marks)
    cv.save("f14_code_bulk")

    core = (ROOT / "sql/core/core_pkg.sql").read_text().split("\n")
    app = (ROOT / "sql/console/app_pkg.sql").read_text().split("\n")
    a = core[31:50]
    k = next(i for i, l in enumerate(app) if l.startswith("  PROCEDURE leader_scan(") and l.endswith(" IS"))
    b = app[k:app.index("  END;", k) + 1]
    cv = Canvas("sql/core/core_pkg.sql  ·  err_pkg (named exceptions)")
    code_pane(cv, "\n".join(a), start=32, label="err_pkg: one named exception per rule, bound to its error code")
    code_pane(cv, "\n".join(b), start=k + 1, label="sql/console/app_pkg.sql: app.leader_scan catches the exceptions by name")
    cv.save("f15_code_exceptions")

    # app.answers: Q1 is 90 lines (30 districts x 3 months); show it in part
    c = load("c14_answers")
    out = c["output"].split("\n")
    q2 = next(i for i, l in enumerate(out) if l.startswith("Q2"))
    first = out[:2 + 24] + [("omit", f"… {q2 - 26} more Q1 lines (all 30 districts x 3 months) not shown; full output in captures/c14_answers.json …")]
    text_fig("f16_answers_1", c["sql"], first, c["captured_at"], note="part 1 of 2")
    second = [("omit", "(continued from part 1, same run)")] + out[q2:]
    text_fig("f16_answers_2", c["sql"], second, c["captured_at"], note="part 2 of 2")

    grid_fig("f17_forecast", "c15_forecast",
             grid_kw={0: {"highlight": lambda r: float(r[8]) < 70}})
    grid_fig("f18_backtest", "c16_backtest")
    grid_fig("f19_forecast_alerts", "c17_forecast_alerts")
    grid_fig("f20_invariants", "c18_invariants")

    corr = (ROOT / "docs/evidence/corruption.txt").read_text().rstrip("\n").split("\n")
    text_fig("f21_corruption",
             "-- Saved output of tests/corruption.sql\n"
             "-- File: docs/evidence/corruption.txt",
             corr, None, label="Saved Output")

    notebook()


def notebook():
    nb = json.loads((ROOT / "py/ask_your_system.ipynb").read_text())
    cv = Canvas("py/ask_your_system.ipynb  ·  saved outputs")
    n = 0
    for cell in nb["cells"]:
        if cell["cell_type"] != "code":
            continue
        n += 1
        srcs = "".join(cell["source"])
        if srcs.strip().startswith("from ask"):
            continue
        code_pane(cv, srcs, lang="py", numbered=False, label=f"In [{cell.get('execution_count') or n}]")
        out = "".join("".join(o.get("text", "")) for o in cell.get("outputs", []))
        lines = []
        for l in out.strip("\n").split("\n"):
            lines += textwrap.wrap(l, 110, subsequent_indent="  ") or [""]
        text_pane(cv, lines)
    cv.save("f22_notebook")


if __name__ == "__main__":
    main()
