"""Capture real output from the running Oracle database for the report.

Read-only: SELECTs and the read procedures named in the brief, plus sql/demo.sql
(dry run, rolled back). Each capture is saved to captures/<id>.json with the exact
statement shown in the figure and the raw output, so every number in an image can
be traced back to this run.
"""
import csv, io, json, subprocess, sys, datetime, pathlib

HERE = pathlib.Path(__file__).parent
OUT = HERE / "captures"
OUT.mkdir(exist_ok=True)
CONN = "umuganda/umuganda_app@//localhost/FREEPDB1"


def sqlplus(script: str, workdir: str | None = None) -> str:
    cmd = ["docker", "exec", "-i"]
    if workdir:
        cmd += ["-w", workdir]
    cmd += ["umuganda-oracle", "sqlplus", "-s", "-L", CONN]
    r = subprocess.run(cmd, input=script, capture_output=True, text=True, timeout=900)
    return r.stdout


def grid(sql: str):
    """Run one SELECT with CSV markup; return (columns, rows)."""
    script = ("SET MARKUP CSV ON DELIMITER , QUOTE ON\nSET FEEDBACK OFF PAGESIZE 50000 LINESIZE 32767 "
              "TRIMSPOOL ON NUMWIDTH 12\nALTER SESSION SET NLS_DATE_FORMAT='YYYY-MM-DD';\n"
              "ALTER SESSION SET NLS_TIMESTAMP_TZ_FORMAT='YYYY-MM-DD HH24:MI';\n"
              + sql.rstrip().rstrip(";") + ";\nEXIT\n")
    raw = sqlplus(script)
    lines = [l for l in raw.splitlines() if l.strip() and not l.startswith("Session altered")]
    if any(l.startswith(("ORA-", "SP2-", "ERROR")) for l in lines):
        sys.exit(f"SQL error:\n{raw}\n--- for:\n{sql}")
    rows = list(csv.reader(io.StringIO("\n".join(lines))))
    return rows[0], rows[1:]


def text(body: str, setup: str = "SET SERVEROUTPUT ON SIZE UNLIMITED\nSET LINESIZE 200 PAGESIZE 200\n") -> str:
    raw = sqlplus(setup + body.rstrip() + "\nEXIT\n")
    return raw.strip("\n")


def save(cid, **kw):
    kw["captured_at"] = db_time
    (OUT / f"{cid}.json").write_text(json.dumps(kw, indent=1, ensure_ascii=False))
    print("saved", cid, file=sys.stderr)


def G(cid, sql, **extra):
    """Grid capture: one or more statements, each shown with its own result grid."""
    sqls = sql if isinstance(sql, list) else [sql]
    parts = []
    for s in sqls:
        cols, rows = grid(s)
        parts.append({"sql": s.strip(), "columns": cols, "rows": rows})
    save(cid, kind="grid", parts=parts, **extra)


def T(cid, shown, body=None, **extra):
    out = text(body or shown)
    save(cid, kind="text", sql=shown.strip(), output=out, **extra)


db_time = grid("SELECT TO_CHAR(SYSTIMESTAMP AT TIME ZONE 'Africa/Kigali','YYYY-MM-DD HH24:MI TZR') now FROM dual")[1][0][0]

only = set(sys.argv[1:])
def want(c): return not only or c in only

# 1. Tables and constraints
if want("c01_tables"):
    G("c01_tables", """
SELECT t.table_name,
       TO_NUMBER(XMLCAST(XMLQUERY('/ROWSET/ROW/C/text()'
         PASSING DBMS_XMLGEN.GETXMLTYPE('SELECT COUNT(*) C FROM "' || t.table_name || '"')
         RETURNING CONTENT) AS VARCHAR2(20)))              AS rows_now,
       COUNT(CASE c.constraint_type WHEN 'P' THEN 1 END) AS pk,
       COUNT(CASE c.constraint_type WHEN 'R' THEN 1 END) AS fk,
       COUNT(CASE c.constraint_type WHEN 'U' THEN 1 END) AS uk,
       COUNT(CASE WHEN c.constraint_type = 'C'
                   AND c.search_condition_vc NOT LIKE '%IS NOT NULL' THEN 1 END) AS ck
  FROM user_tables t
  LEFT JOIN user_constraints c ON c.table_name = t.table_name
 WHERE t.external = 'NO'
   AND t.table_name NOT LIKE 'GEN\\_%' ESCAPE '\\'   -- generator bookkeeping
   AND t.table_name NOT LIKE 'TEST\\_%' ESCAPE '\\'  -- test-suite scratch table
 GROUP BY t.table_name
 ORDER BY t.table_name""")

if want("c02_fk"):
    G("c02_fk", ["""
SELECT c.table_name AS child_table,
       LISTAGG(DISTINCT p.table_name, ', ') WITHIN GROUP (ORDER BY p.table_name) AS references_parents
  FROM user_constraints c
  JOIN user_constraints p ON p.constraint_name = c.r_constraint_name
 WHERE c.constraint_type = 'R' AND c.table_name NOT LIKE 'GEN\\_%' ESCAPE '\\'
 GROUP BY c.table_name
 ORDER BY c.table_name""", """
SELECT DECODE(constraint_type,'P','PRIMARY KEY','R','FOREIGN KEY','U','UNIQUE','C','CHECK') AS kind,
       COUNT(*) AS n
  FROM user_constraints
 WHERE constraint_type IN ('P','R','U','C')
   AND table_name NOT LIKE 'GEN\\_%' ESCAPE '\\' AND table_name NOT LIKE 'TEST\\_%' ESCAPE '\\'
   AND table_name NOT LIKE 'BIN$%'
   AND NOT (constraint_type = 'C' AND search_condition_vc LIKE '%IS NOT NULL')
 GROUP BY constraint_type ORDER BY 1"""])

# 2. Loading
if want("c03_ext"):
    G("c03_ext", ["""
SELECT line_no, province, district, sector, cell, village
  FROM ext_village
 WHERE line_no <= 4 OR (sector = 'Mahama' AND cell IN ('Munini', 'Umunini'))
 ORDER BY line_no FETCH FIRST 14 ROWS ONLY""", """
SELECT line_no, osm_id, name, place, district, sector, lat, lon
  FROM ext_place
 ORDER BY line_no FETCH FIRST 6 ROWS ONLY""", """
SELECT COUNT(*) AS places, COUNT(name) AS named,
       COUNT(*) - COUNT(name) AS unnamed,
       ROUND(100 * (COUNT(*) - COUNT(name)) / COUNT(*), 1) AS pct_unnamed
  FROM ext_place"""])

if want("c04_load_report"):
    T("c04_load_report", "SET SERVEROUTPUT ON SIZE UNLIMITED\nEXEC geo_pkg.print_load_report")

if want("c05_rejects"):
    G("c05_rejects", """
SELECT source, reason_kind, n AS rows_rejected, reason AS example_reason, raw_text AS example_raw_row
  FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY source, reason_kind ORDER BY line_no) rn,
               COUNT(*) OVER (PARTITION BY source, reason_kind) n
          FROM (SELECT r.*, CASE
                   WHEN reason LIKE 'no village named%'      THEN 'name not found in that sector'
                   WHEN reason LIKE '%cannot tell which one' THEN 'ambiguous: several villages match'
                   WHEN reason LIKE 'place type%'            THEN 'not a village-level place'
                   ELSE reason END AS reason_kind
                  FROM stg_reject r) x)
 WHERE rn = 1
 ORDER BY n DESC""")

if want("c06_corrections"):
    G("c06_corrections", ["""
SELECT field, reason, COUNT(*) AS n, MIN(old_value) AS example_old, MIN(new_value) AS example_new
  FROM stg_correction
 GROUP BY field, reason
 ORDER BY n DESC""", """
SELECT d.name AS district, s.name AS sector, c.name AS cell, COUNT(v.village_id) AS villages
  FROM cell c JOIN sector s ON s.sector_id = c.sector_id
  JOIN district d ON d.district_id = s.district_id
  LEFT JOIN village v ON v.cell_id = c.cell_id
 WHERE s.name = 'Mahama' AND d.name = 'Kirehe' AND c.name LIKE '%unini'
 GROUP BY d.name, s.name, c.name""", """
SELECT (SELECT COUNT(*) FROM province) provinces, (SELECT COUNT(*) FROM district) districts,
       (SELECT COUNT(*) FROM sector) sectors, (SELECT COUNT(*) FROM cell) cells,
       (SELECT COUNT(*) FROM village) villages FROM dual"""])

# 3/4/10. Console demo (dry run, rolled back)
if want("c07_demo"):
    raw = sqlplus("@demo.sql\n", workdir="/opt/umuganda/sql")
    save("c07_demo", kind="text", sql="@sql/demo.sql", output=raw.strip("\n"))

# 4. Roles
if want("c08_audit"):
    G("c08_audit", ["""
SELECT refusal, COUNT(*) AS n
  FROM (SELECT CASE
           WHEN message LIKE 'Role % may not %'        THEN 'role not allowed (-20003)'
           WHEN message LIKE '% does not cover %'      THEN 'outside the user''s area (-20004)'
           WHEN message LIKE '% is inactive and cannot do anything%' THEN 'inactive account (-20002)'
           WHEN message LIKE '% is inactive and cannot be recorded%' THEN 'inactive resident (-20013)'
           WHEN message LIKE 'No account %'            THEN 'unknown account (-20001)'
           WHEN message LIKE '%not recognised%'        THEN 'unknown QR card (-20010)'
           WHEN message LIKE '%expired%'               THEN 'expired QR card (-20011)'
           WHEN message LIKE '%replaced or revoked%'   THEN 'revoked QR card (-20012)'
           WHEN message LIKE '%in another village%'    THEN 'resident of another village (-20014)'
           WHEN message LIKE '%already recorded%'      THEN 'double scan (-20015)'
           WHEN message LIKE '%only while it is open%' THEN 'session not open (-20021)'
           WHEN message LIKE '%only on that date%'     THEN 'wrong date (-20022)'
           ELSE 'other rule' END AS refusal
          FROM audit_log WHERE outcome = 'DENIED')
 GROUP BY refusal
 ORDER BY n DESC""", """
SELECT a.logged_at, NVL(u.username, '(id ' || a.actor_id || ')') AS who, a.action, a.outcome, a.message
  FROM audit_log a LEFT JOIN app_user u ON u.user_id = a.actor_id
 WHERE a.outcome = 'DENIED'
   AND (a.message LIKE 'Role % may not %' OR a.message LIKE '% does not cover %'
        OR a.message LIKE '% is inactive %')
 ORDER BY a.audit_id DESC FETCH FIRST 8 ROWS ONLY"""])

if want("c09_dashboard"):
    T("c09_dashboard", "SET SERVEROUTPUT ON SIZE UNLIMITED\nEXEC app.officer_dashboard('officer.d1', DATE '2026-11-01')")

# 5. Triggers and alerts
if want("c10_triggers"):
    G("c10_triggers", """
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers
 ORDER BY table_name, trigger_name""")

if want("c11_alerts"):
    G("c11_alerts", """
SELECT kind, status, COUNT(*) AS n, MIN(created_at) AS first_at, MAX(created_at) AS last_at
  FROM alert
 GROUP BY kind, status
 ORDER BY n DESC""")

# 6. History
if want("c12_history"):
    key = grid("""SELECT MIN(row_key) k FROM change_history h
 WHERE table_name = 'SESSION_REPORT' AND details LIKE 'status: REJECTED -> SUBMITTED%'
   AND EXISTS (SELECT 1 FROM change_history h2 WHERE h2.table_name = 'SESSION_REPORT'
               AND h2.row_key = h.row_key AND h2.details LIKE 'status: SUBMITTED -> APPROVED%')""")[1][0][0]
    G("c12_history", f"""
SELECT h.changed_at, NVL(u.username, h.db_user) AS who, h.operation, h.details
  FROM change_history h LEFT JOIN app_user u ON u.user_id = h.actor_id
 WHERE h.table_name = 'SESSION_REPORT' AND h.row_key = '{key}'
 ORDER BY h.history_id""", row_key=key)

# Packages / PL/SQL features
if want("c13_objects"):
    G("c13_objects", ["""
SELECT object_type, COUNT(*) AS n,
       SUM(CASE WHEN status = 'VALID' THEN 1 ELSE 0 END) AS valid
  FROM user_objects
 WHERE object_type IN ('PACKAGE','PACKAGE BODY','PROCEDURE','FUNCTION','TRIGGER','VIEW','TABLE','SEQUENCE')
   AND object_name NOT LIKE 'BIN$%'
 GROUP BY object_type ORDER BY object_type""", """
SELECT name AS package_name, COUNT(*) AS body_lines,
       SUM(CASE WHEN UPPER(text) LIKE '%BULK COLLECT%' THEN 1 ELSE 0 END) AS bulk_collect,
       SUM(CASE WHEN UPPER(text) LIKE '%FORALL%' THEN 1 ELSE 0 END) AS forall_,
       SUM(CASE WHEN UPPER(text) LIKE '%CURSOR%' THEN 1 ELSE 0 END) AS cursor_
  FROM user_source WHERE type = 'PACKAGE BODY'
 GROUP BY name ORDER BY name"""])

# 7. Answers
if want("c14_answers"):
    T("c14_answers", "SET SERVEROUTPUT ON SIZE UNLIMITED\nEXEC app.answers('admin')")

# 8. Forecast
if want("c15_forecast"):
    G("c15_forecast", """
SELECT d.name AS district, f.forecast_month AS for_month, f.months_of_history AS months,
       ROUND(f.linear_rate * 100, 1) AS linear_pct, ROUND(f.ma3_rate * 100, 1) AS ma3_pct,
       ROUND(f.linear_mae * 100, 2) AS linear_mae, ROUND(f.ma3_mae * 100, 2) AS ma3_mae,
       f.chosen_method, ROUND(f.chosen_rate * 100, 1) AS chosen_pct,
       f.expected_attendees || ' of ' || f.active_residents AS people
  FROM attendance_forecast f JOIN district d ON d.district_id = f.district_id
 ORDER BY f.chosen_rate""")

if want("c16_backtest"):
    G("c16_backtest", ["""
SELECT d.name AS district, b.month, ROUND(b.actual_rate * 100, 1) AS actual_pct,
       ROUND(b.linear_rate * 100, 1) AS linear_pct, ROUND(b.ma3_rate * 100, 1) AS ma3_pct,
       ROUND(ABS(b.linear_rate - b.actual_rate) * 100, 1) AS err_linear,
       ROUND(ABS(b.ma3_rate - b.actual_rate) * 100, 1) AS err_ma3
  FROM forecast_backtest b JOIN district d ON d.district_id = b.district_id
 WHERE d.name = 'Nyarugenge'
 ORDER BY b.month""", """
SELECT COUNT(*) AS districts,
       ROUND(AVG(linear_mae) * 100, 2) AS mean_mae_linear,
       ROUND(AVG(ma3_mae) * 100, 2) AS mean_mae_ma3,
       SUM(CASE WHEN chosen_method = 'LINEAR' THEN 1 ELSE 0 END) AS linear_used,
       SUM(CASE WHEN chosen_method = 'MA3' THEN 1 ELSE 0 END) AS ma3_used,
       SUM(CASE WHEN chosen_rate < 0.70 THEN 1 ELSE 0 END) AS under_70_pct
  FROM attendance_forecast"""])

if want("c17_forecast_alerts"):
    G("c17_forecast_alerts", """
SELECT a.created_at, d.name AS district, a.status, a.message
  FROM alert a JOIN district d ON d.district_id = a.district_id
 WHERE a.kind = 'FORECAST_LOW' AND a.status = 'OPEN'
 ORDER BY a.alert_id""")

# Invariants
if want("c18_invariants"):
    G("c18_invariants", """
SELECT r.name, r.violations, r.checked_at,
       CASE WHEN r.violations = 0 THEN 'holds' ELSE 'VIOLATED' END AS result
  FROM inv_result r
 WHERE r.run_id = (SELECT MAX(run_id) FROM inv_result
                    WHERE run_id IN (SELECT run_id FROM inv_result GROUP BY run_id
                                      HAVING COUNT(*) = (SELECT COUNT(*) FROM inv_check)))
 ORDER BY r.name""")
