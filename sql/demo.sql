-- One Umuganda morning, every role, with the refusals a real day brings.
-- Rehearsal: nothing is kept (app.set_dry_run + ROLLBACK at the end).
--   docker exec -i -w /opt/umuganda/sql umuganda-oracle sqlplus -s umuganda/<pw>@//localhost/FREEPDB1 @demo.sql
SET SERVEROUTPUT ON SIZE UNLIMITED FEEDBACK OFF VERIFY OFF HEADING OFF
WHENEVER SQLERROR EXIT FAILURE

-- Cast: a generated village, its leader and officers, three residents and their cards.
COLUMN leader NEW_VALUE leader NOPRINT
COLUMN officer NEW_VALUE officer NOPRINT
COLUMN other_officer NEW_VALUE other_officer NOPRINT
COLUMN village NEW_VALUE village NOPRINT
COLUMN day NEW_VALUE day NOPRINT
SELECT u.username leader, o.username officer, g.village || ', ' || g.sector || ', ' || g.district village,
       (SELECT username FROM app_user WHERE role = 'AREA_OFFICER' AND district_id IS NOT NULL
         AND district_id <> g.district_id FETCH FIRST 1 ROWS ONLY) other_officer,
       TO_CHAR(gen_pkg.umuganda_day(ADD_MONTHS(clock_pkg.today, 1)), 'YYYY-MM-DD') day
  FROM gen_village gv
  JOIN app_user u ON u.user_id = gv.leader_id
  JOIN app_user o ON o.user_id = gv.officer_id
  JOIN v_village_geo g ON g.village_id = gv.village_id
 ORDER BY gv.village_id FETCH FIRST 1 ROWS ONLY;

COLUMN tok1 NEW_VALUE tok1 NOPRINT
COLUMN tok2 NEW_VALUE tok2 NOPRINT
COLUMN tok3 NEW_VALUE tok3 NOPRINT
COLUMN resident_user NEW_VALUE resident_user NOPRINT
SELECT MAX(CASE WHEN rn = 1 THEN token END) tok1, MAX(CASE WHEN rn = 2 THEN token END) tok2,
       MAX(CASE WHEN rn = 3 THEN token END) tok3
  FROM (SELECT gr.token, ROW_NUMBER() OVER (ORDER BY gr.resident_id) rn
          FROM gen_resident gr JOIN resident r ON r.resident_id = gr.resident_id
          JOIN app_user u ON u.username = '&leader'
         WHERE r.village_id = u.village_id AND r.is_active = 'Y');
SELECT NVL(MAX(u.username), '&leader') resident_user
  FROM resident r JOIN app_user u ON u.user_id = r.user_id
 WHERE u.role = 'RESIDENT' AND r.village_id = (SELECT village_id FROM app_user WHERE username = '&leader');

EXEC app.set_dry_run(TRUE)
PROMPT
PROMPT ===== &village - Umuganda on &day =====
PROMPT
PROMPT --- A week before: the leader plans the session and its work
EXEC clock_pkg.set_fixed(FROM_TZ(TIMESTAMP '&day 09:00:00' - INTERVAL '7' DAY, 'Africa/Kigali'))
EXEC app.leader_plan_session('&leader', DATE '&day')
EXEC app.leader_add_task('&leader', 'DRAINAGE', 'Clear the drainage channel by the school')
EXEC app.leader_open_session('&leader')

PROMPT
PROMPT --- Saturday 07:30: open, scan cards
EXEC clock_pkg.set_fixed(FROM_TZ(TIMESTAMP '&day 07:30:00', 'Africa/Kigali'))
EXEC app.leader_open_session('&leader')
EXEC app.leader_scan('&leader', '&tok1')
EXEC app.leader_scan('&leader', '&tok2')
EXEC app.leader_scan('&leader', '&tok1')
EXEC app.leader_scan('&leader', 'UMG1-0000photocopied0000card0000')
EXEC app.leader_scan('&officer', '&tok3')
EXEC app.leader_scan('&leader', '&tok3')

PROMPT
PROMPT --- 11:00: results, materials, problems, close
COLUMN task NEW_VALUE task NOPRINT
SELECT TO_CHAR(MAX(task_id)) task FROM session_task t JOIN umuganda_session s ON s.session_id = t.session_id
 WHERE s.session_date = DATE '&day' AND s.village_id = (SELECT village_id FROM app_user WHERE username = '&leader');
EXEC clock_pkg.set_fixed(FROM_TZ(TIMESTAMP '&day 11:00:00', 'Africa/Kigali'))
EXEC app.leader_task_result('&leader', &task, 'Y')
EXEC app.leader_record_material('&leader', 'Shovel', 12, 8, 9)
EXEC app.leader_record_material('&leader', 'Shovel', 12, 8, 8)
EXEC app.leader_add_challenge('&leader', 'MISSING_TOOLS', 'Four shovels short')
COLUMN sess NEW_VALUE sess NOPRINT
SELECT TO_CHAR(session_id) sess FROM umuganda_session WHERE session_date = DATE '&day'
   AND village_id = (SELECT village_id FROM app_user WHERE username = '&leader');
EXEC app.leader_submit_report('&leader', &sess, 'Drainage cleared.')
EXEC app.leader_close_session('&leader')
EXEC app.leader_scan('&leader', '&tok3')

PROMPT
PROMPT --- 15:00: report goes in; two officers look at it
EXEC clock_pkg.set_fixed(FROM_TZ(TIMESTAMP '&day 15:00:00', 'Africa/Kigali'))
EXEC app.leader_submit_report('&leader', &sess, 'Drainage cleared; three residents, four shovels short.')
EXEC app.officer_pending_reports('&officer')
EXEC app.officer_approve('&other_officer', &sess)
EXEC app.officer_approve('&officer', &sess, 'Good work')
EXEC app.leader_add_challenge('&leader', 'INJURY', 'added after approval')

PROMPT
PROMPT --- The resident, the alerts and the record of who did what
EXEC app.resident_my_card('&resident_user')
EXEC app.resident_my_sessions('&resident_user')
EXEC app.my_alerts('&leader')
EXEC app.admin_history('admin', 'SESSION_REPORT', '&sess')
EXEC app.admin_history('admin', 'UMUGANDA_SESSION', '&sess')
EXEC app.resident_my_attendance('&resident_user')

ROLLBACK;
EXEC app.set_dry_run(FALSE)
EXEC clock_pkg.reset
PROMPT
PROMPT (rehearsal rolled back; nothing was kept)
EXIT
