-- =====================================================================
-- File 07: FIX + REPAIR WALKTHROUGH (run once with Run Script, F5)
-- Connection must be wpdx_app.
--   Part 1  installs the corrected trg_rr_audit (safe to run any time)
--   Part 2  checks that nothing in the schema is invalid
--   Part 3  runs one repair through its whole life and prints every answer
--   Part 4  shows what the triggers recorded
-- Part 3 picks a fresh water point each time it is run, so it can be repeated.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ---------- Part 1: corrected audit trigger ----------
CREATE OR REPLACE TRIGGER trg_rr_audit
AFTER INSERT OR UPDATE ON repair_request
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
BEGIN
  IF INSERTING THEN
    v_action := 'INSERT';
  ELSE
    v_action := 'UPDATE';
    v_old := 'status=' || :OLD.status || ';priority=' || :OLD.priority
          || ';assigned_to=' || :OLD.assigned_to;
  END IF;

  INSERT INTO audit_log (table_name, record_key, action, old_value, new_value, changed_by)
  VALUES ('REPAIR_REQUEST', TO_CHAR(:NEW.request_id), v_action, v_old,
          'status=' || :NEW.status || ';priority=' || :NEW.priority
            || ';assigned_to=' || :NEW.assigned_to,
          pkg_security.who);
END;
/

-- ---------- Part 2: recompile everything, then list anything still invalid ----------
EXEC DBMS_UTILITY.COMPILE_SCHEMA(USER, FALSE);

SELECT COUNT(*) AS invalid_objects FROM user_objects WHERE status = 'INVALID';
-- If this is not 0, run:  SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;
-- and send the result before going on.

-- ---------- Part 3: the whole life of one repair ----------
DECLARE
  v_district NUMBER;
  v_wp       VARCHAR2(30);
  v_req1     NUMBER;
  v_req2     NUMBER;

  -- runs one call; prints the exact error if the system refuses it
  PROCEDURE run(p_label VARCHAR2, p_call VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('> ' || p_label);
    EXECUTE IMMEDIATE 'BEGIN ' || p_call || '; END;';
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('   ERROR -> ' || SQLERRM);
  END run;
BEGIN
  -- the district with the most Functional water points, and a fresh Functional point in it
  SELECT district_id INTO v_district FROM (
    SELECT sc.district_id
    FROM   water_point w JOIN subcounty sc ON sc.subcounty_id = w.subcounty_id
    WHERE  w.current_status = 'Functional'
    GROUP  BY sc.district_id ORDER BY COUNT(*) DESC)
  WHERE ROWNUM = 1;

  SELECT wpdx_id INTO v_wp FROM (
    SELECT w.wpdx_id
    FROM   water_point w JOIN subcounty sc ON sc.subcounty_id = w.subcounty_id
    WHERE  sc.district_id = v_district AND w.current_status = 'Functional'
    AND    NVL(w.fault_count, 0) = 0
    ORDER  BY w.wpdx_id)
  WHERE ROWNUM = 1;

  DBMS_OUTPUT.PUT_LINE('Using district_id ' || v_district || ' and water point ' || v_wp);
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));

  DBMS_OUTPUT.PUT_LINE('--- SETUP: three users (errors here just mean they already exist)');
  run('register rita',    q'[pkg_security.register_user('rita','Rita Mukamana','rita@mail.com','Passw0rd!')]');
  run('register olivier', q'[pkg_security.register_user('olivier','Olivier Habimana','o@mail.com','Passw0rd!')]');
  run('register tessa',   q'[pkg_security.register_user('tessa','Tessa Uwimana','tessa@mail.com','Passw0rd!')]');
  run('admin logs in',    q'[pkg_security.login('admin','Admin#2026')]');
  run('activate rita',    q'[pkg_security.activate_user('rita')]');
  run('activate olivier', q'[pkg_security.activate_user('olivier')]');
  run('activate tessa',   q'[pkg_security.activate_user('tessa')]');
  run('olivier -> DISTRICT_OFFICER', q'[pkg_security.assign_role('olivier','DISTRICT_OFFICER',]' || v_district || ')');
  run('tessa -> TECHNICIAN',         q'[pkg_security.assign_role('tessa','TECHNICIAN',]' || v_district || ')');

  DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));
  DBMS_OUTPUT.PUT_LINE('--- C. The reporter reports a fault');
  run('rita logs in', q'[pkg_security.login('rita','Passw0rd!')]');
  run('rita reports NO_WATER', q'[pkg_repair.report_fault(']' || v_wp || q'[','NO_WATER','Pump gives no water since Monday')]');
  SELECT MAX(request_id) INTO v_req1 FROM repair_request WHERE wpdx_id = v_wp;
  run('rita reports a 2nd fault on the same point (expect ORA-20202)',
      q'[pkg_repair.report_fault(']' || v_wp || q'[','LEAK')]');
  run('rita tries to assign a technician (expect ORA-20103)',
      'pkg_repair.assign_technician(' || v_req1 || q'[,'tessa')]');
  run('rita lists her reports', 'pkg_repair.list_my_reports');

  DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));
  DBMS_OUTPUT.PUT_LINE('--- D. The officer assigns the technician');
  run('olivier logs in', q'[pkg_security.login('olivier','Passw0rd!')]');
  run('olivier lists open requests', 'pkg_repair.list_open_requests');
  run('olivier assigns tessa', 'pkg_repair.assign_technician(' || v_req1 || q'[,'tessa')]');
  run('olivier tries to close before the work is done (expect ORA-20205)',
      'pkg_repair.close_request(' || v_req1 || q'[,'Looks fine')]');

  DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));
  DBMS_OUTPUT.PUT_LINE('--- E. The technician reports the work done');
  run('tessa logs in', q'[pkg_security.login('tessa','Passw0rd!')]');
  run('tessa lists her tasks', 'pkg_repair.list_my_tasks');
  run('tessa reports the work', 'pkg_repair.report_work_done(' || v_req1
      || q'[,'WORN_PART','Replaced the worn pump seal and tested')]');

  DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));
  DBMS_OUTPUT.PUT_LINE('--- F. The officer closes it (rule 3: the water point becomes Functional)');
  run('olivier logs in', q'[pkg_security.login('olivier','Passw0rd!')]');
  run('olivier closes the request', 'pkg_repair.close_request(' || v_req1
      || q'[,'Pump tested, water flowing normally')]');

  DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));
  DBMS_OUTPUT.PUT_LINE('--- H. Rule 4: a second fault on the same point is RECURRING');
  run('rita logs in', q'[pkg_security.login('rita','Passw0rd!')]');
  run('rita reports a LEAK on the same point (expect priority HIGH, RECURRING)',
      q'[pkg_repair.report_fault(']' || v_wp || q'[','LEAK','Leak at the base of the pump')]');
  SELECT MAX(request_id) INTO v_req2 FROM repair_request WHERE wpdx_id = v_wp;
  run('olivier logs in', q'[pkg_security.login('olivier','Passw0rd!')]');
  run('olivier tries to lower it to LOW (expect ORA-20207)',
      'pkg_repair.set_priority(' || v_req2 || q'[,'LOW')]');

  DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));
  DBMS_OUTPUT.PUT_LINE('Done. The results below show what the triggers recorded.');
END;
/

-- ---------- Part 4: what the triggers did automatically ----------
SELECT request_id, SUBSTR(wpdx_id, 1, 14) AS wpdx_id, status, priority, is_recurring,
       root_cause, created_at, assigned_at, work_done_at, closed_at
FROM   repair_request ORDER BY request_id;

SELECT SUBSTR(wpdx_id, 1, 14) AS wpdx_id, old_status, new_status,
       SUBSTR(reason, 1, 45) AS reason, changed_by, changed_at
FROM   water_point_status_history ORDER BY history_id;

SELECT severity, SUBSTR(message, 1, 90) AS message, created_at FROM alert ORDER BY alert_id;

SELECT table_name, record_key, action, SUBSTR(old_value, 1, 40) AS old_value,
       SUBSTR(new_value, 1, 40) AS new_value, changed_by
FROM   audit_log ORDER BY audit_id;