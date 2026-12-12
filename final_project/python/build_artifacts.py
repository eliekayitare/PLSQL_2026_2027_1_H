"""Build the report visuals and PDF from data/analysis_summary.json."""
from __future__ import annotations

import json
import math
from datetime import date
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_LEFT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import (
    Image as RLImage,
    KeepTogether,
    PageBreak,
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)
from xml.sax.saxutils import escape


ROOT = Path(__file__).resolve().parents[1]
SUMMARY = json.loads((ROOT / "data" / "analysis_summary.json").read_text(encoding="utf-8"))
SCREENSHOTS = ROOT / "screenshots"
OUTPUTS = ROOT / "outputs"
SCREENSHOTS.mkdir(exist_ok=True)
OUTPUTS.mkdir(exist_ok=True)

NAVY = (18, 38, 62)
BLUE = (43, 118, 184)
TEAL = (45, 153, 132)
GOLD = (215, 155, 53)
RED = (195, 79, 76)
INK = (44, 57, 72)
MUTED = (107, 122, 138)
GRID = (224, 231, 237)
PALE = (244, 248, 251)


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    options = [
        Path("C:/Windows/Fonts/seguisb.ttf" if bold else "C:/Windows/Fonts/segoeui.ttf"),
        Path("C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf"),
    ]
    for path in options:
        if path.exists():
            return ImageFont.truetype(str(path), size)
    return ImageFont.load_default()


def chart_canvas(title: str, subtitle: str = "") -> tuple[Image.Image, ImageDraw.ImageDraw]:
    image = Image.new("RGB", (1440, 820), "white")
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, 1440, 132), fill=NAVY)
    draw.text((64, 34), title, font=font(38, True), fill="white")
    if subtitle:
        draw.text((66, 88), subtitle, font=font(20), fill=(199, 215, 229))
    return image, draw


def horizontal_bars(items: list[dict], path: Path, title: str, subtitle: str, color=BLUE) -> None:
    image, draw = chart_canvas(title, subtitle)
    left, right, top, row_h = 360, 1020, 190, 57
    max_value = max(item["count"] for item in items)
    for i, item in enumerate(items):
        y = top + i * row_h
        draw.text((left - 20, y + 5), str(item["label"]), anchor="ra", font=font(21), fill=INK)
        bar_w = int((right - left) * item["count"] / max_value)
        draw.rounded_rectangle((left, y, left + bar_w, y + 30), radius=8, fill=color)
        draw.text((left + bar_w + 16, y + 2), f'{item["count"]:,}  ({item["share_pct"]:.2f}%)',
                  font=font(18, True), fill=INK)
        draw.line((left, y + 42, right, y + 42), fill=GRID, width=1)
    draw.text((65, 766), "Source: AWS Honeypot Attack Data, supplied CSV. Counts use retained observations.",
              font=font(17), fill=MUTED)
    image.save(path)


def protocols_chart(path: Path) -> None:
    items = SUMMARY["protocols"]
    image, draw = chart_canvas("Observed events by protocol", "TCP dominates the recorded traffic mix")
    colors_list = [BLUE, TEAL, GOLD]
    cx, cy, radius = 440, 450, 245
    start = -90
    total = sum(item["count"] for item in items)
    for item, color in zip(items, colors_list):
        angle = 360 * item["count"] / total
        draw.pieslice((cx-radius, cy-radius, cx+radius, cy+radius), start, start+angle,
                      fill=color, outline="white", width=5)
        start += angle
    draw.ellipse((cx-145, cy-145, cx+145, cy+145), fill="white")
    draw.text((cx, cy-30), f"{total:,}", anchor="mm", font=font(43, True), fill=NAVY)
    draw.text((cx, cy+22), "observations", anchor="mm", font=font(20), fill=MUTED)
    for i, (item, color) in enumerate(zip(items, colors_list)):
        y = 320 + i * 105
        draw.rounded_rectangle((850, y, 886, y+36), radius=7, fill=color)
        draw.text((915, y-2), item["label"], font=font(26, True), fill=INK)
        draw.text((915, y+39), f'{item["count"]:,}  |  {item["share_pct"]:.2f}%', font=font(21), fill=MUTED)
    draw.text((65, 766), "Protocol shares are among all source rows; ICMP port fields are not recorded.",
              font=font(17), fill=MUTED)
    image.save(path)


def daily_chart(path: Path) -> None:
    series = SUMMARY["time"]["daily_series"]
    prediction = SUMMARY["prediction"]
    image, draw = chart_canvas("Daily honeypot event volume and next-day forecast",
                               "Source timestamps are used as recorded; their timezone is not specified")
    x0, y0, x1, y1 = 105, 190, 1320, 675
    max_y = max(15000, math.ceil(max(s["count"] for s in series) / 2500) * 2500)
    for tick in range(0, max_y + 1, 2500):
        y = y1 - int((y1-y0) * tick / max_y)
        draw.line((x0, y, x1, y), fill=GRID, width=2)
        draw.text((x0-18, y), f"{tick:,}", anchor="rm", font=font(16), fill=MUTED)
    xs = [x0 + int((x1-x0) * i / (len(series)-1)) for i in range(len(series))]
    ys = [y1 - int((y1-y0) * row["count"] / max_y) for row in series]
    train_end = SUMMARY["prediction"]["chronological_split_train_days"] - 1
    draw.rectangle((x0, y0, xs[train_end], y1), fill=(242, 248, 252))
    for tick in range(0, max_y + 1, 2500):
        y = y1 - int((y1-y0) * tick / max_y)
        draw.line((x0, y, x1, y), fill=GRID, width=1)
        draw.text((x0-18, y), f"{tick:,}", anchor="rm", font=font(16), fill=MUTED)
    for i in range(len(xs)-1):
        draw.line((xs[i], ys[i], xs[i+1], ys[i+1]), fill=BLUE, width=3)
    threshold = prediction["training_90th_percentile_warning_threshold"]
    thresh_y = y1 - int((y1-y0) * threshold / max_y)
    draw.line((x0, thresh_y, x1, thresh_y), fill=GOLD, width=3)
    fx = x1 + 38
    fy = y1 - int((y1-y0) * prediction["forecast_value"] / max_y)
    draw.line((xs[-1], ys[-1], fx, fy), fill=RED, width=4)
    draw.ellipse((fx-9, fy-9, fx+9, fy+9), fill=RED)
    labels = [series[0]["date"], series[len(series)//4]["date"], series[len(series)//2]["date"],
              series[3*len(series)//4]["date"], series[-1]["date"]]
    idxs = [0, len(series)//4, len(series)//2, 3*len(series)//4, len(series)-1]
    for idx, label in zip(idxs, labels):
        draw.text((xs[idx], y1+23), label, anchor="ma", font=font(16), fill=MUTED)
    draw.text((x0, 720), f"Forecast {prediction['forecast_date']}: {prediction['forecast_value']:,.0f} observations",
              font=font(20, True), fill=RED)
    draw.text((760, 720), f"Training p90 review threshold: {threshold:,.1f}", font=font(19, True), fill=(171, 119, 27))
    draw.text((65, 778), "The gray-blue section is the 152-day training period; the holdout covers the final 38 days.",
              font=font(16), fill=MUTED)
    image.save(path)


def forecast_chart(path: Path) -> None:
    methods = SUMMARY["prediction"]["methods"]
    image, draw = chart_canvas("Forecast methods compared", "Chronological holdout: 38 days, after 152 training days")
    vals = [("Last-day naive", methods["last_day_naive"]),
            ("Trailing 7-day mean", methods["trailing_7_day_mean"])]
    max_val = max(x[1]["mae"] for x in vals)
    x0, max_w = 360, 850
    for i, (label, score) in enumerate(vals):
        y = 300 + i * 185
        draw.text((x0-28, y+18), label, anchor="ra", font=font(24, True), fill=INK)
        width = int(max_w * score["mae"] / (max_val * 1.12))
        color = TEAL if i == 0 else BLUE
        draw.rounded_rectangle((x0, y, x0+width, y+54), radius=11, fill=color)
        draw.text((x0+width+18, y+6), f'MAE {score["mae"]:,.3f}', font=font(23, True), fill=INK)
        draw.text((x0, y+72), f'RMSE {score["rmse"]:,.3f}', font=font(19), fill=MUTED)
    diff = (vals[1][1]["mae"] - vals[0][1]["mae"]) / vals[1][1]["mae"] * 100
    draw.text((65, 766), f"Last-day naive reduced holdout MAE by {diff:.1f}% versus the trailing seven-day mean.",
              font=font(18), fill=MUTED)
    image.save(path)


def interface_preview(path: Path) -> None:
    image = Image.new("RGB", (1440, 860), (236, 240, 244))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle((35, 30, 1405, 825), radius=22, fill=(20, 27, 36))
    draw.rounded_rectangle((35, 30, 1405, 105), radius=22, fill=(42, 53, 67))
    draw.rectangle((35, 75, 1405, 105), fill=(42, 53, 67))
    draw.ellipse((63, 58, 81, 76), fill=RED)
    draw.ellipse((94, 58, 112, 76), fill=GOLD)
    draw.ellipse((125, 58, 143, 76), fill=TEAL)
    draw.text((184, 52), "SQL Developer / SQLcl - Option B workflow preview", font=font(21, True), fill="white")
    draw.text((76, 138), "Package output format (figures from the supplied-CSV analysis)", font=font(24, True), fill=(244, 190, 93))
    lines = [
        "CYBER INCIDENT TRACKER - CURRENT SUMMARY",
        "------------------------------------------------------",
        "Loaded incident observations : 451,581",
        "Rejected source rows         : reported per import batch",
        "Open alerts                  : computed from current rows",
        "Data period                  : 2013-03-03 to 2013-09-08",
        "",
        "PROPOSAL ANSWERS",
        "1) Countries with most events        China      191,394",
        "2) Top source IP                    175.146.199.252  18,472",
        "3) Most frequent protocol           TCP       327,991",
        "4) Leading protocol / target port   TCP / 1433 109,425",
        "5) Busiest monitored host           groucho-tokyo 126,189",
        "",
        "Available calls: CYBER_UI_PKG.DASHBOARD, ANSWER_PROPOSAL_QUESTIONS,",
        "CHANGE_INCIDENT_STATUS, ADD_INVESTIGATION_NOTE, ACKNOWLEDGE_ALERT,",
        "IMPORT_KAGGLE_FILE and SHOW_IMPORT_REPORT.",
    ]
    y = 198
    for line in lines:
        draw.text((84, y), line, font=font(22 if line else 15, line.startswith("CYBER") or line.startswith("PROPOSAL")),
                  fill=(212, 224, 235) if line else (20, 27, 36))
        y += 38
    draw.text((76, 775), "Live Oracle 21c XE run: 451,581 rows loaded, 0 rejected, 108,030 retained duplicates.",
              font=font(18), fill=(178, 190, 203))
    image.save(path)


def build_charts() -> None:
    horizontal_bars(SUMMARY["top_countries"][:8], SCREENSHOTS / "country_findings.png",
                    "Observed events by source country", "Geolocation labels are not verified attacker identities", BLUE)
    horizontal_bars(SUMMARY["top_hosts"][:8], SCREENSHOTS / "host_findings.png",
                    "Observed events by monitored host", "Distribution across the nine honeypot hosts", TEAL)
    protocols_chart(SCREENSHOTS / "protocol_findings.png")
    daily_chart(SCREENSHOTS / "daily_volume_forecast.png")
    forecast_chart(SCREENSHOTS / "forecast_methods.png")
    interface_preview(SCREENSHOTS / "sql_developer_interface_preview.png")


def report_pdf() -> None:
    doc = SimpleDocTemplate(
        str(OUTPUTS / "Cyber_Incident_Tracker_Report.pdf"), pagesize=A4,
        rightMargin=17*mm, leftMargin=17*mm, topMargin=18*mm, bottomMargin=17*mm,
        title="Cyber Incident Tracker - Project Report",
        author="Christian KARURANGA (27839)",
    )
    styles = getSampleStyleSheet()
    styles.add(ParagraphStyle(name="CoverTitle2", parent=styles["Title"], fontName="Helvetica-Bold",
                              fontSize=27, leading=32, textColor=colors.HexColor("#12263E"), alignment=TA_LEFT, spaceAfter=8))
    styles.add(ParagraphStyle(name="SubTitle2", parent=styles["Normal"], fontSize=12, leading=17,
                              textColor=colors.HexColor("#52677A"), spaceAfter=12))
    styles.add(ParagraphStyle(name="Section2", parent=styles["Heading1"], fontSize=17, leading=21,
                              textColor=colors.HexColor("#173B5E"), spaceBefore=4, spaceAfter=8))
    styles.add(ParagraphStyle(name="Body2", parent=styles["BodyText"], fontSize=9.2, leading=13,
                              textColor=colors.HexColor("#2C3948"), spaceAfter=6))
    styles.add(ParagraphStyle(name="Small2", parent=styles["BodyText"], fontSize=7.8, leading=10,
                              textColor=colors.HexColor("#52677A"), spaceAfter=4))
    styles.add(ParagraphStyle(name="Callout2", parent=styles["BodyText"], fontSize=10, leading=14,
                              textColor=colors.HexColor("#173B5E"), backColor=colors.HexColor("#EEF5FA"),
                              borderColor=colors.HexColor("#B7D0E2"), borderWidth=0.6, borderPadding=8,
                              spaceBefore=5, spaceAfter=9))
    story = []
    p = SUMMARY["prediction"]
    d = SUMMARY["dataset"]
    q = SUMMARY["quality"]
    def para(text: str, style="Body2") -> Paragraph:
        return Paragraph(text, styles[style])
    def table(rows, widths, font_size=8):
        t = Table(rows, colWidths=widths, repeatRows=1, hAlign="LEFT")
        t.setStyle(TableStyle([
            ("BACKGROUND", (0,0), (-1,0), colors.HexColor("#173B5E")),
            ("TEXTCOLOR", (0,0), (-1,0), colors.white),
            ("FONTNAME", (0,0), (-1,0), "Helvetica-Bold"),
            ("FONTNAME", (0,1), (-1,-1), "Helvetica"),
            ("FONTSIZE", (0,0), (-1,-1), font_size),
            ("LEADING", (0,0), (-1,-1), font_size+2),
            ("VALIGN", (0,0), (-1,-1), "TOP"),
            ("GRID", (0,0), (-1,-1), .35, colors.HexColor("#D7E0E7")),
            ("ROWBACKGROUNDS", (0,1), (-1,-1), [colors.white, colors.HexColor("#F4F8FB")]),
            ("LEFTPADDING", (0,0), (-1,-1), 6), ("RIGHTPADDING", (0,0), (-1,-1), 6),
            ("TOPPADDING", (0,0), (-1,-1), 5), ("BOTTOMPADDING", (0,0), (-1,-1), 5),
        ]))
        return t
    def chart(name: str, width: float, height: float):
        return RLImage(str(SCREENSHOTS / name), width=width, height=height)

    story += [Spacer(1, 24*mm), para("CYBER INCIDENT TRACKER", "CoverTitle2"),
              para("Cyberattack monitoring and analysis system", "SubTitle2"),
              para("Project report | Christian KARURANGA | Student ID 27839 | Oracle PL/SQL, Option B", "Body2"),
              Spacer(1, 5*mm),
              para("A database-first workflow for loading and cleaning public honeypot observations, prioritizing review, recording investigation decisions, and comparing simple daily volume forecasts.", "Callout2"),
              Spacer(1, 4*mm)]
    metrics = [
        ["451,581", "observations"], ["190", "calendar days"], ["20", "related tables"], ["5", "automatic actions"],
    ]
    metric_cells = []
    for value, label in metrics:
        metric_cells.append(Paragraph(f'<font size="19" color="#173B5E"><b>{value}</b></font><br/><font size="8" color="#52677A">{label}</font>', styles["Body2"]))
    mt = Table([metric_cells], colWidths=[42*mm]*4)
    mt.setStyle(TableStyle([("BACKGROUND",(0,0),(-1,-1),colors.HexColor("#F1F6FA")),
                            ("BOX",(0,0),(-1,-1),.6,colors.HexColor("#D7E0E7")),
                            ("INNERGRID",(0,0),(-1,-1),.6,colors.HexColor("#D7E0E7")),
                            ("ALIGN",(0,0),(-1,-1),"CENTER"),("VALIGN",(0,0),(-1,-1),"MIDDLE"),
                            ("TOPPADDING",(0,0),(-1,-1),12),("BOTTOMPADDING",(0,0),(-1,-1),12)]))
    story += [mt, Spacer(1, 9*mm), para("Project summary", "Section2"),
              para("The system is based on the proposal for a cyber incident tracker. The project uses the Kaggle AWS Honeypot Attack Data file provided by the student. The CSV was analyzed locally to produce the findings in this report. The Oracle install scripts, PL/SQL ETL and Option B interface were then run on Oracle Database 21c Express Edition.", "Body2"),
              para("Execution note: the install scripts, external table and PL/SQL import were run on Oracle Database 21c XE. The full CSV loaded as a single batch: 451,581 rows read, 451,581 rows loaded, 0 rejected, with 108,030 retained duplicate fingerprints. Running the scripts for the first time exposed several Oracle syntax and logic errors; they are listed in FIXES.md and were corrected.", "Callout2"),
              para("Source: Kaggle, AWS Honeypot Attack Data, CC0/public domain. Source period: 2013-03-03 to 2013-09-08.", "Small2"), PageBreak()]

    story += [para("1. Problem, users and business rules", "Section2"),
              para("Security staff need a consistent way to review the volume, sources, target services and destinations of observed honeypot events. The tracker preserves the source record and its uncertainty, highlights service targets that meet a defined severity policy, and records investigation status and notes. Geolocation values are descriptive labels only; they do not identify a person or prove where an attack was launched.", "Body2")]
    role_rows = [["Application role", "Responsibilities"]]
    role_rows += [
        ["Security Analyst", "Review dashboard and reports; add immutable investigation notes; change allowed statuses with reasons; acknowledge alerts; save forecasts."],
        ["IT Administrator", "Review incidents and alerts; add notes; change status; manage monitored hosts; reopen resolved incidents."],
        ["System Administrator", "Bootstrap first account; administer application users/roles; maintain reference data; import data."],
        ["Data Importer", "Load CSV to staging; validate and promote a batch; review row-level rejects and import totals."],
        ["Decision Maker", "Read proposal reports, aggregate views and saved forecasts."],
    ]
    story += [table([[para(escape(x),"Small2") for x in row] for row in role_rows], [38*mm, 130*mm], 8), Spacer(1, 5*mm),
              para("Key database-enforced rules", "Section2"),
              para("1. Event time, monitored host, protocol and event type are required. Protocol and port ranges are validated in PL/SQL and database constraints. Source event fields and severity cannot be edited after insert.", "Body2"),
              para("2. Status transitions follow NEW to INVESTIGATING to RESOLVED to CLOSED. Reopening RESOLVED requires IT Administrator or System Administrator. Every transition needs a reason.", "Body2"),
              para("3. Only active application users with the required role can act. Packages check access at every operation, and DML triggers apply the same checks to direct SQL Developer changes. Notes, source staging, rejected rows and audit history are append-only.", "Body2"),
              para("4. Severity is assigned by a documented port/protocol rule. High or critical incidents create an alert; daily host totals update automatically; resolution time is filled by the status trigger. A separate forecast trigger creates a warning when the forecast crosses its threshold.", "Body2"), PageBreak()]

    story += [para("2. Database and data pipeline", "Section2"),
              para("The relational design contains 20 application tables with primary keys, foreign keys, unique keys, check constraints and indexes. It separates users and roles, reference values, import evidence, incidents and follow-up records. The original fields enter a staging table before PL/SQL validation. Valid observations are promoted with BULK COLLECT and FORALL; rejected observations remain linked to the batch with the raw row and reason.", "Body2")]
    schema_rows = [["Area", "Tables and purpose"]] + [
        ["Access", "APP_ROLES, APP_USERS, USER_ROLE_ASSIGNMENTS"],
        ["Reference dimensions", "MONITORED_HOSTS, COUNTRIES, NETWORK_PROTOCOLS, ATTACK_TYPES, INCIDENT_STATUSES, SEVERITY_LEVELS, SOURCE_IPS"],
        ["Import and quality", "IMPORT_BATCHES, STG_ATTACK_RAW, REJECTED_ATTACK_ROWS"],
        ["Operations", "INCIDENTS, INVESTIGATION_NOTES, DAILY_HOST_SUMMARY, ALERTS, FORECASTS"],
        ["History", "INCIDENT_AUDIT, USER_ACTION_HISTORY"],
    ]
    story += [table([[para(escape(x),"Small2") for x in row] for row in schema_rows], [42*mm, 126*mm], 8), Spacer(1, 5*mm),
              para("Data cleaning decisions", "Section2")]
    clean_rows = [["Issue in supplied file", "Decision"]] + [
        ["83 extra trailing values", "Each matched Washington, D.C. split by an unquoted comma. Reconstruct only this known pattern; reject any unknown trailing-field pattern."],
        ["406,770 blank event types", "Keep as UNKNOWN; do not guess a type."],
        ["44,811 missing source and destination ports", "Keep each missing port as NULL; never replace with zero."],
        ["108,030 exact repeated raw rows", "Keep and flag normalized repeated fingerprints. Minute-resolution data cannot establish duplicate ingestion."],
        ["Missing / unparseable location", "Keep unknown or NULL; only set out-of-range/unparseable coordinates to NULL and record a note."],
        ["Bad required fields or format", "Keep in staging and rejected-row table with code, human-readable reason and raw value."],
    ]
    story += [table([[para(escape(x),"Small2") for x in row] for row in clean_rows], [47*mm, 121*mm], 7.5), Spacer(1, 5*mm),
              para(f"The supplied parse has {d['source_columns']} fields, including a mostly blank trailing field. The input contains {d['source_rows']:,} rows. The analysis found no invalid timestamps, protocols, IPv4 strings, numeric ports or post-repair coordinates outside allowed ranges.", "Callout2"),
              para("The ETL external table uses a 16th trailing field to detect the known comma shift. Import uses a server-side Oracle DIRECTORY; the CSV must be placed where the database server can read it.", "Body2"), PageBreak()]

    story += [para("3. Findings from the full CSV", "Section2"),
              para("The summary below comes from a full-file analysis of all 451,581 supplied rows. It is reproducible with `python/analyze_dataset.py`; aggregate charts in the notebook are also designed to query the database reporting views after the import is run.", "Body2"),
              chart("country_findings.png", 174*mm, 99*mm), Spacer(1, 3*mm),
              para("Finding 1. China is the most frequent source-country label at 191,394 observations (42.38%), followed by the United States at 90,005 (19.93%). These are IP geolocation labels and are not actor attribution.", "Body2"),
              chart("protocol_findings.png", 174*mm, 99*mm),
              para(f"Finding 2. TCP accounts for {SUMMARY['protocols'][0]['count']:,} events ({SUMMARY['protocols'][0]['share_pct']:.2f}%). TCP destination port 1433 is the leading protocol/port group with {SUMMARY['protocol_destination_ports'][0]['count']:,} events ({SUMMARY['protocol_destination_ports'][0]['share_pct']:.2f}%).", "Body2"), PageBreak()]

    story += [para("4. Target concentration and forecast", "Section2"),
              chart("host_findings.png", 174*mm, 99*mm),
              para(f"Finding 3. {SUMMARY['top_hosts'][0]['label']} is the busiest monitored host with {SUMMARY['top_hosts'][0]['count']:,} events ({SUMMARY['top_hosts'][0]['share_pct']:.2f}%). The busiest day is {SUMMARY['time']['peak_day']} with {SUMMARY['time']['peak_day_count']:,} events. Also, {SUMMARY['event_types'][0]['count']:,} rows (90.08%) have no source event type, which limits classification findings.", "Body2"),
              chart("daily_volume_forecast.png", 174*mm, 99*mm),
              para("The prediction target is the next calendar day's total event observations. The chronological evaluation uses the first 152 days for training and the last 38 for holdout. A training-period 90th percentile is the warning threshold.", "Body2"),
              chart("forecast_methods.png", 174*mm, 90*mm)]

    methods_rows = [["Method", "Holdout MAE", "Holdout RMSE"],
                    ["Last-day naive", f"{p['methods']['last_day_naive']['mae']:,.3f}", f"{p['methods']['last_day_naive']['rmse']:,.3f}"],
                    ["Trailing 7-day mean", f"{p['methods']['trailing_7_day_mean']['mae']:,.3f}", f"{p['methods']['trailing_7_day_mean']['rmse']:,.3f}"]]
    story += [para("Forecast result", "Section2"),
              table([[para(escape(x),"Small2") for x in row] for row in methods_rows], [64*mm, 52*mm, 52*mm], 8), Spacer(1, 4*mm),
              para(f"The selected last-day naive method estimates {p['forecast_value']:,.0f} events for {p['forecast_date']}, equal to the observed September 8 count of {p['last_day_baseline']:,.0f}. Its holdout MAE is lower than the trailing seven-day mean. The training p90 threshold is {p['training_90th_percentile_warning_threshold']:,.1f}; the recorded historical estimate is below it, so the forecast alert trigger would not create a warning for this date.", "Callout2"),
              para("The forecast and threshold are historical demonstrations on 2013 honeypot observations. They are not current operational threat intelligence and should not be used for present-day incident response.", "Body2"),
              para("System use", "Section2"),
              para("The notebook compares the two methods with a time-ordered holdout, selects the lower-MAE method, and can save the forecast through a role-checked PL/SQL procedure. The forecast table records the method, baseline, threshold, test error, user and creation time. A database trigger opens an alert only when the saved estimate exceeds the threshold.", "Body2"), PageBreak()]

    story += [para("5. Question feature, security and run status", "Section2"),
              para("A user asks a question in normal words. A small fixed router selects an approved aggregate query, and the system reads only `VW_AI_*` views. It does not interpolate user text into SQL. A separate Oracle reader receives SELECT only on those views and EXECUTE on `CYBER_AI_AUTH_PKG`, which exposes read-only login and application-role checks. The Python connection starts a read-only transaction. A local Ollama model may summarize the returned rows; if unavailable or ungrounded, the system returns a deterministic answer from the same rows.", "Body2"),
              para("Example questions include: Which countries have the most recorded events? Which monitored host has the highest count? What protocols and ports appear most often? How many rows were rejected? The approved view determines whether each answer is available.", "Body2"),
              para("Technical components", "Section2"),
              para("SQL files provide the schema, seed references, security package, incident package, triggers, bulk ETL, external table, views, Option B interface and least-privilege grants. PL/SQL uses procedures, functions, explicit cursors, packages, custom application errors, triggers, BULK COLLECT and FORALL. The notebook provides charts, holdout evaluation and AI questions.", "Body2"),
              para("Run status and next setup", "Section2"),
              para("The CSV analysis, charts and report are generated locally by the Python scripts. The SQL project was installed and tested against Oracle Database 21c XE (see FIXES.md): the schema compiles with no invalid objects, the external table reads all 451,581 rows, the PL/SQL import loads them as one batch, and the Streamlit interface was used to view the dashboard, ask a question, save a forecast, and add investigation notes and a status change, all recorded in the audit history. Figure: the live dashboard below. README.md gives the ordered setup steps.", "Callout2"),
              chart("live_dashboard.png", 120*mm, 92.6*mm),
              para("Figure: live dashboard reading the Oracle views after the import.", "Small2"),
              para("Data source: Kaggle, AWS Honeypot Attack Data, CC0/public domain. Results describe this supplied 2013 honeypot file only. The full machine-readable quality report is included as `data/analysis_summary.json`.", "Small2")]

    def footer(canvas, doc_):
        canvas.saveState()
        w, h = A4
        canvas.setStrokeColor(colors.HexColor("#D7E0E7"))
        canvas.line(17*mm, 12*mm, w-17*mm, 12*mm)
        canvas.setFont("Helvetica", 8)
        canvas.setFillColor(colors.HexColor("#687A8A"))
        canvas.drawString(17*mm, 7*mm, "Cyber Incident Tracker | Christian KARURANGA (27839)")
        canvas.drawRightString(w-17*mm, 7*mm, f"Page {doc_.page}")
        canvas.restoreState()

    doc.build(story, onFirstPage=footer, onLaterPages=footer)


if __name__ == "__main__":
    build_charts()
    report_pdf()
    print(f"Created report and visuals under {ROOT}")
