-- Proves each invariant can fire: corrupt the live data one way at a time
-- (bypassing the packages with direct SQL), check that exactly the expected
-- invariant reports it, and roll back. Run after ./run.sh generate.
SET SERVEROUTPUT ON SIZE UNLIMITED FEEDBACK OFF VERIFY OFF
WHENEVER SQLERROR EXIT FAILURE
DECLARE
  v_open_sess  NUMBER;   -- closed, attendance, no report: editable
  v_sub_sess   NUMBER;   -- report SUBMITTED
  v_planned    NUMBER;   -- a session still PLANNED (made here)
  v_att_res    NUMBER;
  v_officer    NUMBER;
  v_admin      NUMBER;
  v_res_user   NUMBER;
  v_fired      PLS_INTEGER := 0;
  v_missed     PLS_INTEGER := 0;
  v_sample     VARCHAR2(400);

  PROCEDURE expect(p_inv VARCHAR2, p_how VARCHAR2, p_dml VARCHAR2) IS
    n NUMBER;
  BEGIN
    SAVEPOINT corrupt;
    EXECUTE IMMEDIATE p_dml;
    n := inv_pkg.count_violations(p_inv, v_sample);
    ROLLBACK TO corrupt;
    IF n > 0 THEN
      v_fired := v_fired + 1;
      DBMS_OUTPUT.PUT_LINE('  fired   ' || RPAD(p_inv, 28) || p_how);
    ELSE
      v_missed := v_missed + 1;
      DBMS_OUTPUT.PUT_LINE('  SILENT  ' || RPAD(p_inv, 28) || p_how);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO corrupt;
      v_missed := v_missed + 1;
      DBMS_OUTPUT.PUT_LINE('  ERROR   ' || RPAD(p_inv, 28) || p_how || ': ' || SQLERRM);
  END;

  PROCEDURE blocked(p_inv VARCHAR2, p_how VARCHAR2, p_dml VARCHAR2) IS
  BEGIN
    SAVEPOINT corrupt;
    EXECUTE IMMEDIATE p_dml;
    ROLLBACK TO corrupt;
    v_missed := v_missed + 1;
    DBMS_OUTPUT.PUT_LINE('  ACCEPTED ' || RPAD(p_inv, 27) || p_how || ' (the database should have refused)');
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO corrupt;
      v_fired := v_fired + 1;
      DBMS_OUTPUT.PUT_LINE('  blocked ' || RPAD(p_inv, 28) || p_how || ' -> ' || SUBSTR(SQLERRM, 1, 60));
  END;
BEGIN
  SELECT MIN(s.session_id) INTO v_open_sess FROM umuganda_session s
   WHERE s.status = 'CLOSED' AND s.attended_count > 0
     AND NOT EXISTS (SELECT 1 FROM session_report r WHERE r.session_id = s.session_id);
  SELECT MIN(session_id) INTO v_sub_sess FROM session_report WHERE status = 'SUBMITTED';
  SELECT MIN(resident_id) INTO v_att_res FROM attendance WHERE session_id = v_open_sess;
  SELECT MIN(user_id) INTO v_officer FROM app_user WHERE role = 'AREA_OFFICER';
  SELECT MIN(user_id) INTO v_admin FROM app_user WHERE role = 'ADMIN';
  SELECT MIN(user_id) INTO v_res_user FROM app_user WHERE role = 'RESIDENT';
  DBMS_OUTPUT.PUT_LINE('Corrupting session ' || v_open_sess || ' / report ' || v_sub_sess);
  IF v_open_sess IS NULL OR v_sub_sess IS NULL THEN
    raise_application_error(-20000, 'Needs generated data with an unreported and a submitted session.');
  END IF;

  -- geo
  expect('GEO_STAGING_CONSERVED', 'a staged row goes missing', 'DELETE FROM stg_village WHERE line_no = 100');
  expect('GEO_PLACES_CONSERVED', 'a rejected place loses its reason',
         'DELETE FROM stg_reject WHERE source = ''PLACES'' AND ROWNUM = 1');
  expect('GEO_ACCEPTED_ARE_VILLAGES', 'a staged row flips to rejected',
         'UPDATE stg_village SET verdict = ''REJECTED'' WHERE line_no = 100');
  expect('GEO_NO_EMPTY_AREAS', 'a cell with no villages',
         'INSERT INTO cell (sector_id, name) SELECT MIN(sector_id), ''Empty test cell'' FROM sector');
  -- identity
  expect('LINKED_ACCOUNT_SAME_VILLAGE', 'resident linked to an officer account',
         'UPDATE resident SET user_id = ' || v_officer || ' WHERE resident_id = ' || v_att_res);
  expect('NATIONAL_ID_CONSISTENT', 'birth date no longer matches the ID',
         'UPDATE resident SET birth_date = ADD_MONTHS(birth_date, -24) WHERE resident_id = ' || v_att_res);
  blocked('ONE_ACTIVE_QR', 'second active card',
          'INSERT INTO qr_code (resident_id, token, issued_on) VALUES (' || v_att_res || ', ''UMG1-x'', SYSDATE)');
  blocked('ONE_ACTIVE_LEADER', 'second active leader',
          'INSERT INTO app_user (username, full_name, role, village_id) SELECT ''dup.leader'', ''x'', ''VILLAGE_LEADER'', village_id FROM umuganda_session WHERE session_id = ' || v_open_sess);
  -- sessions
  expect('SCAN_ON_SESSION_DATE', 'scan moved to the next day',
         'UPDATE attendance SET scanned_at = scanned_at + 1 WHERE session_id = ' || v_open_sess);
  expect('SCANNED_BY_VILLAGE_LEADER', 'scan credited to the admin',
         'UPDATE attendance SET scanned_by = ' || v_admin || ' WHERE session_id = ' || v_open_sess);
  expect('ATTENDEE_IN_VILLAGE', 'attendee moved to another village',
         'UPDATE resident SET village_id = (SELECT MIN(village_id) FROM village) WHERE resident_id = ' || v_att_res);
  expect('QR_VALID_AT_SCAN', 'card expired before the scan',
         'UPDATE qr_code SET expires_on = issued_on + 1 WHERE qr_id IN (SELECT qr_id FROM attendance WHERE session_id = ' || v_open_sess || ')');
  blocked('MATERIAL_WITHIN_ALLOCATION', 'used more than allocated',
          'UPDATE session_material SET qty_used = qty_allocated + 1 WHERE session_id = ' || v_open_sess);
  expect('TASK_DONE_AFTER_OPEN', 'task completed in a session never opened',
         'UPDATE umuganda_session SET status = ''PLANNED'', closed_at = NULL WHERE session_id = ' || v_open_sess);
  -- reports
  expect('REPORT_COMPLETE', 'report for a session with no tasks',
         'BEGIN DELETE FROM session_task WHERE session_id = ' || v_open_sess || '; '
         || 'INSERT INTO session_report (session_id, status, submitted_by, submitted_at) '
         || 'SELECT ' || v_open_sess || ', ''SUBMITTED'', ' || v_admin || ', SYSTIMESTAMP FROM dual; END;');
  expect('REPORT_FROZEN', 'report dated before the work it covers',
         'UPDATE session_report SET submitted_at = submitted_at - 30 WHERE session_id = ' || v_sub_sess);
  expect('REVIEWER_IN_AREA', 'report reviewed by a resident',
         'UPDATE session_report SET reviewed_by = ' || v_res_user || ', reviewed_at = SYSTIMESTAMP WHERE session_id = ' || v_sub_sess);
  blocked('REPORT_FROZEN', 'scan deleted under a submitted report',
          'DELETE FROM attendance WHERE session_id = ' || v_sub_sess);
  -- automation
  expect('ATTENDED_COUNT_MATCHES', 'counter off by one',
         'UPDATE umuganda_session SET attended_count = attended_count + 1 WHERE session_id = ' || v_open_sess);
  expect('SHORTAGE_ALERTED', 'shortage alerts deleted', 'DELETE FROM alert WHERE kind = ''MATERIAL_SHORTAGE''');
  blocked('QR_EXPIRY_AFTER_ISSUE', 'card expiring before issue',
          'UPDATE qr_code SET expires_on = issued_on - 1 WHERE ROWNUM = 1');
  expect('ABSENCE_ALERT_JUSTIFIED', 'absence alert for someone who came',
         'INSERT INTO alert (kind, session_id, resident_id, message, created_at) VALUES (''ABSENT_3_IN_A_ROW'', '
         || v_open_sess || ', ' || v_att_res || ', ''x'', SYSTIMESTAMP)');
  -- history
  expect('DECISIONS_IN_HISTORY', 'history of closings erased',
         'DELETE FROM change_history WHERE table_name = ''UMUGANDA_SESSION''');
  expect('TOKENS_NOT_IN_HISTORY', 'token copied into history',
         'INSERT INTO change_history (changed_at, db_user, table_name, row_key, operation, details) '
         || 'VALUES (SYSTIMESTAMP, USER, ''QR_CODE'', ''1'', ''UPDATE'', ''token: UMG1-abc'')');
  -- forecast
  expect('FORECAST_TABLE_SOUND', 'worse method chosen',
         'UPDATE attendance_forecast SET chosen_method = CASE chosen_method WHEN ''LINEAR'' THEN ''MA3'' ELSE ''LINEAR'' END '
         || 'WHERE linear_mae <> ma3_mae AND ROWNUM = 1');
  expect('FORECAST_ALERTS_MATCH', 'forecast warning repeated',
         'INSERT INTO alert (kind, district_id, message, created_at) SELECT kind, district_id, message, created_at '
         || 'FROM alert WHERE kind = ''FORECAST_LOW'' AND status = ''OPEN'' AND ROWNUM = 1');
  -- core
  expect('DENIALS_EXPLAINED', 'refusal without a message',
         'INSERT INTO audit_log (action, outcome) VALUES (''X'', ''DENIED'')');

  DBMS_OUTPUT.PUT_LINE(v_fired || ' corruptions caught, ' || v_missed || ' missed');
  IF v_missed > 0 THEN
    raise_application_error(-20000, v_missed || ' corruption(s) not caught');
  END IF;
END;
/
EXIT
