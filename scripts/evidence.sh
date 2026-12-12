#!/usr/bin/env bash
# Regenerates the saved outputs in docs/evidence/ from the running database.
# Run after ./run.sh all. (9_ask_your_system.txt comes from py/ask.py.)
set -euo pipefail
cd "$(dirname "$0")/.."
CONN="umuganda/${UMUGANDA_PASSWORD:-umuganda_app}@//localhost/FREEPDB1"
E=docs/evidence
# sql WORKDIR: runs the script on stdin, drops blank lines at the start and end.
sql() { { echo "SET SERVEROUTPUT ON SIZE UNLIMITED FEEDBACK OFF VERIFY OFF PAGESIZE 5000 LINESIZE 170 TAB OFF TRIMSPOOL ON TRIMOUT ON"; cat; } |
        docker exec -i -w "/opt/umuganda/${1:-sql}" umuganda-oracle sqlplus -s -L "$CONN" | sed -e 's/[[:space:]]*$//' | sed -e '/./,$!d' | cat -s; }

sql > $E/1_tables_and_constraints.txt <<'SQL'
PROMPT Application tables with row counts and constraints (PK/FK/UNIQUE/CHECK)
COLUMN table_name FORMAT A24
COLUMN object_type FORMAT A20
SELECT t.table_name,
       TO_NUMBER(XMLCAST(XMLQUERY('/ROWSET/ROW/C/text()' PASSING DBMS_XMLGEN.GETXMLTYPE(
         'SELECT COUNT(*) C FROM "' || t.table_name || '"') RETURNING CONTENT) AS VARCHAR2(20))) AS num_rows_now,
       COUNT(CASE c.constraint_type WHEN 'P' THEN 1 END) pk, COUNT(CASE c.constraint_type WHEN 'R' THEN 1 END) fk,
       COUNT(CASE c.constraint_type WHEN 'U' THEN 1 END) uk,
       COUNT(CASE WHEN c.constraint_type = 'C' AND c.search_condition_vc NOT LIKE '%IS NOT NULL' THEN 1 END) ck
  FROM user_tables t LEFT JOIN user_constraints c ON c.table_name = t.table_name
 WHERE t.external = 'NO' AND t.table_name NOT LIKE 'GEN\_%' ESCAPE '\' AND t.table_name NOT LIKE 'TEST\_%' ESCAPE '\'
 GROUP BY t.table_name ORDER BY t.table_name;
PROMPT
PROMPT PL/SQL objects
SELECT object_type, COUNT(*) n FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PACKAGE', 'PACKAGE BODY', 'TRIGGER', 'VIEW') GROUP BY object_type ORDER BY object_type;
SELECT COUNT(*) AS invalid_objects FROM user_objects WHERE status = 'INVALID';
SQL

sql > $E/2_load_report.txt <<'SQL'
EXEC geo_pkg.print_load_report
PROMPT
PROMPT Rejected rows are kept in STG_REJECT with a reason; two examples of each kind:
COLUMN source FORMAT A7
COLUMN reason FORMAT A62
COLUMN raw_row FORMAT A90
SELECT source, reason, raw_row FROM (
  SELECT source, reason, SUBSTR(raw_text, 1, 90) raw_row, ROW_NUMBER() OVER (PARTITION BY source,
           CASE WHEN reason LIKE 'no village named%' THEN 'name' WHEN reason LIKE 'place type%' THEN 'type'
                WHEN reason LIKE '%cannot tell%' THEN 'ambiguous' ELSE reason END ORDER BY line_no) rn
    FROM stg_reject) WHERE rn <= 2 ORDER BY source, reason;
SQL

sql > $E/5_6_triggers_history.txt <<'SQL'
PROMPT Triggers (automatic actions, locks and history)
COLUMN trigger_name FORMAT A30
COLUMN table_name FORMAT A20
COLUMN trigger_type FORMAT A16
COLUMN triggering_event FORMAT A28
SELECT trigger_name, table_name, trigger_type, triggering_event FROM user_triggers ORDER BY table_name, trigger_name;
PROMPT
PROMPT Alerts raised automatically, by kind
COLUMN kind FORMAT A20
SELECT kind, COUNT(*) n FROM alert GROUP BY kind ORDER BY n DESC;
PROMPT
PROMPT History rows by table and operation (who/what/when in CHANGE_HISTORY)
SELECT table_name, operation, COUNT(*) n FROM change_history GROUP BY table_name, operation ORDER BY 1, 2;
PROMPT
PROMPT Example: the history of one report that was sent back and resubmitted
COLUMN at_time FORMAT A16
COLUMN who FORMAT A14
COLUMN details FORMAT A120 WORD_WRAPPED
SELECT TO_CHAR(h.changed_at, 'YYYY-MM-DD HH24:MI') at_time, u.username who, h.operation, h.details
  FROM change_history h LEFT JOIN app_user u ON u.user_id = h.actor_id
 WHERE h.table_name = 'SESSION_REPORT' AND h.row_key = (
   SELECT MIN(row_key) FROM change_history WHERE table_name = 'SESSION_REPORT' AND details LIKE 'status: REJECTED -> SUBMITTED%')
 ORDER BY h.history_id;
SQL

sql > $E/7_answers_by_role.txt <<'SQL'
PROMPT The same procedure answers for the caller's own area.
COLUMN d NEW_VALUE d NOPRINT
COLUMN s NEW_VALUE s NOPRINT
COLUMN l NEW_VALUE l NOPRINT
SET HEADING OFF
SELECT 'officer.d' || MIN(district_id) d FROM district;
SELECT 'officer.s' || MIN(s.sector_id) s FROM sector s WHERE s.district_id = (SELECT MIN(district_id) FROM district);
SELECT MIN(username) l FROM app_user WHERE role = 'VILLAGE_LEADER' AND village_id IN
  (SELECT village_id FROM v_village_geo WHERE sector_id = REGEXP_SUBSTR('&s', '[0-9]+$'));
PROMPT ===== A district officer: EXEC app.answers('&d') =====
EXEC app.answers('&d')
PROMPT
PROMPT ===== A sector officer in that district: EXEC app.answers('&s') =====
EXEC app.answers('&s')
PROMPT
PROMPT ===== A village leader has no area answers =====
EXEC app.answers('&l')
SQL

{ sql <<'SQL'
EXEC app.officer_forecast('admin')
EXEC app.answers('admin')
SQL
  (cd py && uv run forecast_diff.py); } > $E/8_forecast_and_answers.txt
echo "@demo.sql" | sql > $E/10_console_demo.txt
./run.sh check > $E/invariants.txt
echo "@corruption.sql" | sql tests > $E/corruption.txt
WALK_STEPS=${WALK_STEPS:-200} SEED=${SEED:-101} ./run.sh test > $E/tests.txt
tail -n 1 $E/invariants.txt $E/corruption.txt $E/tests.txt
