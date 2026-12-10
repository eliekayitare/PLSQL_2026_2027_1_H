-- =====================================================================
-- File 06: REPAIR WORKFLOW (procedures, business rules, triggers)
-- Run as wpdx_app with Run Script (F5), AFTER 05_security.sql.
--
-- Life of a repair request:
--   REPORTER reports a fault          -> OPEN
--   DISTRICT_OFFICER assigns a tech   -> ASSIGNED     (proposal rule 5)
--   TECHNICIAN reports work done      -> WORK_DONE
--   DISTRICT_OFFICER approves + closes-> CLOSED       (proposal rule 3:
--                                        closing updates the water point)
--   (an OPEN request can also be REJECTED by the officer)
--
-- Proposal rule 4: a recurring fault (a new fault on a water point that
-- already had one in the last 12 months) is automatically a priority.
--
-- Error codes:  -20201 not found       -20202 request already open
--               -20203 wrong district  -20204 invalid/missing input
--               -20205 wrong state     -20206 invalid status change
--               -20207 recurring priority  -20208 status needs a reason
-- =====================================================================

-- ---------- 1. water_point gets two counters (kept by a trigger) ----------
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE water_point ADD (fault_count NUMBER DEFAULT 0)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE != -1430 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE water_point ADD (last_fault_date DATE)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE != -1430 THEN RAISE; END IF;
END;
/

-- ---------- 2. Rebuild repair_request with the columns the workflow needs ----------
-- (only allowed while it is empty, so no data can be lost)
DECLARE
  n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM repair_request;
  IF n = 0 THEN
    EXECUTE IMMEDIATE 'DROP TABLE repair_request PURGE';
  ELSE
    RAISE_APPLICATION_ERROR(-20999, 'repair_request already has data; table not rebuilt.');
  END IF;
END;
/

CREATE TABLE repair_request (
  request_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  wpdx_id         VARCHAR2(30) NOT NULL REFERENCES water_point(wpdx_id),
  reported_by     NUMBER NOT NULL REFERENCES app_user(user_id),
  assigned_to     NUMBER REFERENCES app_user(user_id),
  fault_type      VARCHAR2(20) NOT NULL
                    CHECK (fault_type IN ('LEAK','NO_WATER','PUMP_BROKEN',
                                          'LOW_PRESSURE','CONTAMINATED','OTHER')),
  description     VARCHAR2(500),
  priority        VARCHAR2(10) DEFAULT 'MEDIUM' NOT NULL
                    CHECK (priority IN ('LOW','MEDIUM','HIGH','CRITICAL')),
  status          VARCHAR2(12) DEFAULT 'OPEN' NOT NULL
                    CHECK (status IN ('OPEN','ASSIGNED','WORK_DONE','CLOSED','REJECTED')),
  is_recurring    CHAR(1) DEFAULT 'N' NOT NULL CHECK (is_recurring IN ('Y','N')),
  root_cause      VARCHAR2(25)
                    CHECK (root_cause IN ('WORN_PART','PIPE_DAMAGE','VANDALISM',
                                          'NO_POWER_OR_FUEL','LACK_OF_MAINTENANCE','OTHER')),
  work_note       VARCHAR2(500),
  resolution_note VARCHAR2(500),
  created_at      DATE DEFAULT SYSDATE NOT NULL,
  assigned_at     DATE,
  work_done_at    DATE,
  closed_at       DATE
);

CREATE INDEX ix_rr_wp     ON repair_request(wpdx_id);
CREATE INDEX ix_rr_status ON repair_request(status);

-- Backstop for "one open request per water point": works even for direct DML.
CREATE UNIQUE INDEX ux_rr_one_open ON repair_request
  (CASE WHEN status IN ('OPEN','ASSIGNED','WORK_DONE') THEN wpdx_id END);

-- ---------- 3. The package: one procedure per user action ----------
CREATE OR REPLACE PACKAGE pkg_repair AS
  -- The reason for the status change in progress. Actions set it before they
  -- touch water_point; a trigger refuses any status change without it.
  g_reason VARCHAR2(300);

  e_not_found      EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_found,      -20201);
  e_open_exists    EXCEPTION; PRAGMA EXCEPTION_INIT(e_open_exists,    -20202);
  e_wrong_district EXCEPTION; PRAGMA EXCEPTION_INIT(e_wrong_district, -20203);
  e_invalid_input  EXCEPTION; PRAGMA EXCEPTION_INIT(e_invalid_input,  -20204);
  e_bad_state      EXCEPTION; PRAGMA EXCEPTION_INIT(e_bad_state,      -20205);

  PROCEDURE report_fault(p_wpdx_id VARCHAR2, p_fault_type VARCHAR2,
                         p_description VARCHAR2 DEFAULT NULL);    -- REPORTER, DISTRICT_OFFICER
  PROCEDURE assign_technician(p_request_id NUMBER, p_technician VARCHAR2); -- DISTRICT_OFFICER
  PROCEDURE set_priority(p_request_id NUMBER, p_priority VARCHAR2);        -- DISTRICT_OFFICER
  PROCEDURE report_work_done(p_request_id NUMBER, p_root_cause VARCHAR2,
                             p_work_note VARCHAR2);                        -- TECHNICIAN
  PROCEDURE close_request(p_request_id NUMBER, p_resolution_note VARCHAR2);-- DISTRICT_OFFICER
  PROCEDURE reject_request(p_request_id NUMBER, p_reason VARCHAR2);        -- DISTRICT_OFFICER
  PROCEDURE update_status(p_wpdx_id VARCHAR2, p_new_status VARCHAR2,
                          p_reason VARCHAR2);                  -- DISTRICT_OFFICER, ADMIN

  PROCEDURE list_my_reports;      -- REPORTER: own cases and their status
  PROCEDURE list_my_tasks;        -- TECHNICIAN: tasks assigned to me
  PROCEDURE list_open_requests;   -- DISTRICT_OFFICER (own district), ADMIN (all)
END pkg_repair;
/

CREATE OR REPLACE PACKAGE BODY pkg_repair AS

  ---------------------------------------------------------------- helpers
  FUNCTION wp_district(p_wpdx_id VARCHAR2) RETURN NUMBER IS
    v_n NUMBER;
    v_d NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM water_point WHERE wpdx_id = p_wpdx_id;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR(-20201, 'Water point not found: ' || p_wpdx_id);
    END IF;
    SELECT sc.district_id INTO v_d
    FROM   water_point w LEFT JOIN subcounty sc ON sc.subcounty_id = w.subcounty_id
    WHERE  w.wpdx_id = p_wpdx_id;
    RETURN v_d;
  END wp_district;

  -- Officers and technicians may only act inside their own district.
  PROCEDURE check_district(p_wpdx_id VARCHAR2) IS
    v_wp_d NUMBER := wp_district(p_wpdx_id);
  BEGIN
    IF pkg_security.get_role IN ('DISTRICT_OFFICER', 'TECHNICIAN') THEN
      IF v_wp_d IS NULL OR v_wp_d <> pkg_security.get_district THEN
        RAISE_APPLICATION_ERROR(-20203,
          'Water point ' || p_wpdx_id || ' is outside your district.');
      END IF;
    END IF;
  END check_district;

  FUNCTION get_request(p_id NUMBER) RETURN repair_request%ROWTYPE IS
    v repair_request%ROWTYPE;
  BEGIN
    SELECT * INTO v FROM repair_request WHERE request_id = p_id;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20201, 'Repair request not found: ' || p_id);
  END get_request;

  PROCEDURE need_text(p_value VARCHAR2, p_what VARCHAR2) IS
  BEGIN
    IF p_value IS NULL OR LENGTH(TRIM(p_value)) < 5 THEN
      RAISE_APPLICATION_ERROR(-20204, p_what || ' is required (at least 5 characters).');
    END IF;
  END need_text;

  ---------------------------------------------------------------- actions
  PROCEDURE report_fault(p_wpdx_id VARCHAR2, p_fault_type VARCHAR2,
                         p_description VARCHAR2 DEFAULT NULL) IS
    v_type  VARCHAR2(20) := UPPER(TRIM(p_fault_type));
    v_dist  NUMBER;
    v_open  NUMBER;
    v_id    NUMBER;
    v_prio  VARCHAR2(10);
    v_rec   CHAR(1);
  BEGIN
    pkg_security.require_role('REPORTER,DISTRICT_OFFICER');
    IF v_type IS NULL OR v_type NOT IN ('LEAK','NO_WATER','PUMP_BROKEN',
                                        'LOW_PRESSURE','CONTAMINATED','OTHER') THEN
      RAISE_APPLICATION_ERROR(-20204, 'Invalid fault type "' || p_fault_type ||
        '". Valid: LEAK, NO_WATER, PUMP_BROKEN, LOW_PRESSURE, CONTAMINATED, OTHER.');
    END IF;
    v_dist := wp_district(p_wpdx_id);        -- raises if the water point does not exist
    check_district(p_wpdx_id);

    SELECT MIN(request_id) INTO v_open FROM repair_request
    WHERE  wpdx_id = p_wpdx_id AND status IN ('OPEN', 'ASSIGNED', 'WORK_DONE');
    IF v_open IS NOT NULL THEN
      RAISE_APPLICATION_ERROR(-20202, 'Water point ' || p_wpdx_id ||
        ' already has an open repair request (#' || v_open || ').');
    END IF;

    g_reason := 'Fault reported: ' || v_type;
    INSERT INTO repair_request (wpdx_id, reported_by, fault_type, description)
    VALUES (p_wpdx_id, pkg_security.get_user_id, v_type, SUBSTR(p_description, 1, 500))
    RETURNING request_id, priority, is_recurring INTO v_id, v_prio, v_rec;
    g_reason := NULL;

    DBMS_OUTPUT.PUT_LINE('Fault reported. Request #' || v_id || ', priority ' || v_prio
      || CASE WHEN v_rec = 'Y' THEN ' (RECURRING fault on this water point)' END || '.');
  EXCEPTION WHEN OTHERS THEN
    g_reason := NULL;
    RAISE;
  END report_fault;

  -- Proposal rule 5: ONLY a district officer assigns technicians.
  PROCEDURE assign_technician(p_request_id NUMBER, p_technician VARCHAR2) IS
    v_req    repair_request%ROWTYPE;
    v_tid    NUMBER;
    v_tact   CHAR(1);
    v_tdist  NUMBER;
    v_trole  VARCHAR2(30);
  BEGIN
    pkg_security.require_role('DISTRICT_OFFICER');
    v_req := get_request(p_request_id);
    check_district(v_req.wpdx_id);
    IF v_req.status NOT IN ('OPEN', 'ASSIGNED') THEN
      RAISE_APPLICATION_ERROR(-20205, 'Request #' || p_request_id || ' is ' || v_req.status
        || '. Technicians can only be assigned to OPEN or ASSIGNED requests.');
    END IF;

    BEGIN
      SELECT u.user_id, u.is_active, u.district_id, r.role_name
      INTO   v_tid, v_tact, v_tdist, v_trole
      FROM   app_user u JOIN app_role r ON r.role_id = u.role_id
      WHERE  u.username = LOWER(TRIM(p_technician));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20201, 'User not found: ' || p_technician);
    END;
    IF v_trole <> 'TECHNICIAN' THEN
      RAISE_APPLICATION_ERROR(-20205, p_technician || ' is a ' || v_trole || ', not a TECHNICIAN.');
    END IF;
    IF v_tact <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20205, 'Technician ' || p_technician || ' is not active.');
    END IF;
    IF v_tdist IS NULL OR v_tdist <> wp_district(v_req.wpdx_id) THEN
      RAISE_APPLICATION_ERROR(-20203, 'Technician ' || p_technician
        || ' works in a different district from this water point.');
    END IF;

    UPDATE repair_request SET assigned_to = v_tid, status = 'ASSIGNED'
    WHERE  request_id = p_request_id;
    DBMS_OUTPUT.PUT_LINE('Request #' || p_request_id || ' assigned to ' || LOWER(TRIM(p_technician)) || '.');
  END assign_technician;

  PROCEDURE set_priority(p_request_id NUMBER, p_priority VARCHAR2) IS
    v_req  repair_request%ROWTYPE;
    v_prio VARCHAR2(10) := UPPER(TRIM(p_priority));
  BEGIN
    pkg_security.require_role('DISTRICT_OFFICER');
    v_req := get_request(p_request_id);
    check_district(v_req.wpdx_id);
    IF v_prio IS NULL OR v_prio NOT IN ('LOW','MEDIUM','HIGH','CRITICAL') THEN
      RAISE_APPLICATION_ERROR(-20204, 'Invalid priority. Valid: LOW, MEDIUM, HIGH, CRITICAL.');
    END IF;
    IF v_req.status IN ('CLOSED', 'REJECTED') THEN
      RAISE_APPLICATION_ERROR(-20205, 'Request #' || p_request_id || ' is already ' || v_req.status || '.');
    END IF;
    UPDATE repair_request SET priority = v_prio WHERE request_id = p_request_id;  -- trigger guards rule 4
    DBMS_OUTPUT.PUT_LINE('Request #' || p_request_id || ' priority set to ' || v_prio || '.');
  END set_priority;

  PROCEDURE report_work_done(p_request_id NUMBER, p_root_cause VARCHAR2,
                             p_work_note VARCHAR2) IS
    v_req   repair_request%ROWTYPE;
    v_cause VARCHAR2(25) := UPPER(TRIM(p_root_cause));
  BEGIN
    pkg_security.require_role('TECHNICIAN');
    v_req := get_request(p_request_id);
    IF v_req.assigned_to IS NULL OR v_req.assigned_to <> pkg_security.get_user_id THEN
      RAISE_APPLICATION_ERROR(-20205, 'Request #' || p_request_id || ' is not assigned to you.');
    END IF;
    IF v_req.status <> 'ASSIGNED' THEN
      RAISE_APPLICATION_ERROR(-20205, 'Request #' || p_request_id || ' is ' || v_req.status
        || ': work can only be reported on ASSIGNED requests.');
    END IF;
    IF v_cause IS NULL OR v_cause NOT IN ('WORN_PART','PIPE_DAMAGE','VANDALISM',
                                          'NO_POWER_OR_FUEL','LACK_OF_MAINTENANCE','OTHER') THEN
      RAISE_APPLICATION_ERROR(-20204, 'Invalid root cause. Valid: WORN_PART, PIPE_DAMAGE, '
        || 'VANDALISM, NO_POWER_OR_FUEL, LACK_OF_MAINTENANCE, OTHER.');
    END IF;
    need_text(p_work_note, 'A work note');

    UPDATE repair_request
    SET    status = 'WORK_DONE', root_cause = v_cause, work_note = SUBSTR(TRIM(p_work_note), 1, 500)
    WHERE  request_id = p_request_id;
    DBMS_OUTPUT.PUT_LINE('Work reported on request #' || p_request_id
      || '. Waiting for the district officer to approve and close it.');
  END report_work_done;

  -- Proposal rule 3: closing a repair updates its status in the system
  -- (the trigger trg_rr_close_sync sets the water point back to Functional).
  PROCEDURE close_request(p_request_id NUMBER, p_resolution_note VARCHAR2) IS
    v_req repair_request%ROWTYPE;
  BEGIN
    pkg_security.require_role('DISTRICT_OFFICER');
    v_req := get_request(p_request_id);
    check_district(v_req.wpdx_id);
    IF v_req.status <> 'WORK_DONE' THEN
      RAISE_APPLICATION_ERROR(-20205, 'Request #' || p_request_id || ' is ' || v_req.status
        || ': only WORK_DONE requests can be closed.');
    END IF;
    need_text(p_resolution_note, 'A resolution note');

    g_reason := 'Repair #' || p_request_id || ' closed: ' || SUBSTR(TRIM(p_resolution_note), 1, 200);
    UPDATE repair_request
    SET    status = 'CLOSED', resolution_note = SUBSTR(TRIM(p_resolution_note), 1, 500)
    WHERE  request_id = p_request_id;
    g_reason := NULL;
    DBMS_OUTPUT.PUT_LINE('Request #' || p_request_id || ' closed. Water point '
      || v_req.wpdx_id || ' is now Functional.');
  EXCEPTION WHEN OTHERS THEN
    g_reason := NULL;
    RAISE;
  END close_request;

  PROCEDURE reject_request(p_request_id NUMBER, p_reason VARCHAR2) IS
    v_req repair_request%ROWTYPE;
  BEGIN
    pkg_security.require_role('DISTRICT_OFFICER');
    v_req := get_request(p_request_id);
    check_district(v_req.wpdx_id);
    IF v_req.status <> 'OPEN' THEN
      RAISE_APPLICATION_ERROR(-20205, 'Request #' || p_request_id || ' is ' || v_req.status
        || ': only OPEN requests can be rejected.');
    END IF;
    need_text(p_reason, 'A rejection reason');
    UPDATE repair_request
    SET    status = 'REJECTED', resolution_note = SUBSTR(TRIM(p_reason), 1, 500)
    WHERE  request_id = p_request_id;
    DBMS_OUTPUT.PUT_LINE('Request #' || p_request_id || ' rejected.');
  END reject_request;

  -- Manual status change: a reason is mandatory (and a trigger enforces it).
  PROCEDURE update_status(p_wpdx_id VARCHAR2, p_new_status VARCHAR2, p_reason VARCHAR2) IS
    v_status VARCHAR2(40) := TRIM(p_new_status);
  BEGIN
    pkg_security.require_role('DISTRICT_OFFICER,ADMIN');
    check_district(p_wpdx_id);
    IF v_status IS NULL OR v_status NOT IN ('Functional', 'Functional, needs repair',
         'Functional, not in use', 'Non-Functional', 'Non-Functional, dry season',
         'Abandoned/Decommissioned') THEN
      RAISE_APPLICATION_ERROR(-20204, 'Invalid status "' || p_new_status ||
        '". Valid: Functional; Functional, needs repair; Functional, not in use; '
        || 'Non-Functional; Non-Functional, dry season; Abandoned/Decommissioned.');
    END IF;
    need_text(p_reason, 'A reason for the status change');

    g_reason := SUBSTR(TRIM(p_reason), 1, 300);
    UPDATE water_point SET current_status = v_status, last_updated = SYSDATE
    WHERE  wpdx_id = p_wpdx_id;
    g_reason := NULL;
    DBMS_OUTPUT.PUT_LINE('Water point ' || p_wpdx_id || ' is now: ' || v_status || '.');
  EXCEPTION WHEN OTHERS THEN
    g_reason := NULL;
    RAISE;
  END update_status;

  ---------------------------------------------------------------- views
  PROCEDURE list_my_reports IS
    v_uid NUMBER;
    v_n   PLS_INTEGER := 0;
  BEGIN
    pkg_security.require_role('REPORTER');
    v_uid := pkg_security.get_user_id;
    DBMS_OUTPUT.PUT_LINE(RPAD('ID', 6) || RPAD('WATER POINT', 16) || RPAD('FAULT', 14)
      || RPAD('PRIORITY', 10) || RPAD('STATUS', 11) || 'REPORTED');
    FOR r IN (SELECT request_id, wpdx_id, fault_type, priority, status, created_at
              FROM   repair_request WHERE reported_by = v_uid ORDER BY request_id DESC) LOOP
      v_n := v_n + 1;
      DBMS_OUTPUT.PUT_LINE(RPAD(r.request_id, 6) || RPAD(r.wpdx_id, 16) || RPAD(r.fault_type, 14)
        || RPAD(r.priority, 10) || RPAD(r.status, 11) || TO_CHAR(r.created_at, 'YYYY-MM-DD'));
    END LOOP;
    IF v_n = 0 THEN DBMS_OUTPUT.PUT_LINE('(you have not reported any faults yet)'); END IF;
  END list_my_reports;

  PROCEDURE list_my_tasks IS
    v_uid NUMBER;
    v_n   PLS_INTEGER := 0;
  BEGIN
    pkg_security.require_role('TECHNICIAN');
    v_uid := pkg_security.get_user_id;
    DBMS_OUTPUT.PUT_LINE(RPAD('ID', 6) || RPAD('WATER POINT', 16) || RPAD('FAULT', 14)
      || RPAD('PRIORITY', 10) || 'ASSIGNED');
    FOR r IN (SELECT request_id, wpdx_id, fault_type, priority, assigned_at
              FROM   repair_request WHERE assigned_to = v_uid AND status = 'ASSIGNED'
              ORDER  BY CASE priority WHEN 'CRITICAL' THEN 1 WHEN 'HIGH' THEN 2
                                      WHEN 'MEDIUM' THEN 3 ELSE 4 END, assigned_at) LOOP
      v_n := v_n + 1;
      DBMS_OUTPUT.PUT_LINE(RPAD(r.request_id, 6) || RPAD(r.wpdx_id, 16) || RPAD(r.fault_type, 14)
        || RPAD(r.priority, 10) || TO_CHAR(r.assigned_at, 'YYYY-MM-DD'));
    END LOOP;
    IF v_n = 0 THEN DBMS_OUTPUT.PUT_LINE('(no tasks assigned to you)'); END IF;
  END list_my_tasks;

  PROCEDURE list_open_requests IS
    v_role VARCHAR2(30);
    v_dist NUMBER;
    v_n    PLS_INTEGER := 0;
  BEGIN
    pkg_security.require_role('DISTRICT_OFFICER,ADMIN');
    v_role := pkg_security.get_role;
    v_dist := pkg_security.get_district;
    DBMS_OUTPUT.PUT_LINE(RPAD('ID', 6) || RPAD('WATER POINT', 16) || RPAD('FAULT', 14)
      || RPAD('PRIORITY', 10) || RPAD('STATUS', 11) || RPAD('RECURRING', 10) || 'TECHNICIAN');
    FOR r IN (SELECT q.request_id, q.wpdx_id, q.fault_type, q.priority, q.status,
                     q.is_recurring, t.username AS tech
              FROM   repair_request q
              JOIN   water_point w       ON w.wpdx_id = q.wpdx_id
              LEFT   JOIN subcounty sc   ON sc.subcounty_id = w.subcounty_id
              LEFT   JOIN app_user t     ON t.user_id = q.assigned_to
              WHERE  q.status IN ('OPEN', 'ASSIGNED', 'WORK_DONE')
              AND    (v_role = 'ADMIN' OR sc.district_id = v_dist)
              ORDER  BY CASE q.priority WHEN 'CRITICAL' THEN 1 WHEN 'HIGH' THEN 2
                                        WHEN 'MEDIUM' THEN 3 ELSE 4 END, q.created_at) LOOP
      v_n := v_n + 1;
      DBMS_OUTPUT.PUT_LINE(RPAD(r.request_id, 6) || RPAD(r.wpdx_id, 16) || RPAD(r.fault_type, 14)
        || RPAD(r.priority, 10) || RPAD(r.status, 11) || RPAD(r.is_recurring, 10) || NVL(r.tech, '-'));
    END LOOP;
    IF v_n = 0 THEN DBMS_OUTPUT.PUT_LINE('(no open requests)'); END IF;
  END list_open_requests;

END pkg_repair;
/

-- ---------- 4. Triggers: automatic actions ----------

-- AUTO 1 (rule 4): priority is set automatically when a fault is reported.
--   recurring fault (same water point, last fault < 12 months ago) -> HIGH
--   non-functional point serving 500+ people                       -> one level up
CREATE OR REPLACE TRIGGER trg_rr_before_ins
BEFORE INSERT ON repair_request
FOR EACH ROW
DECLARE
  v_status VARCHAR2(40);
  v_pop    NUMBER;
  v_last   DATE;
  v_prio   VARCHAR2(10);
BEGIN
  SELECT current_status, local_population, last_fault_date
  INTO   v_status, v_pop, v_last
  FROM   water_point WHERE wpdx_id = :NEW.wpdx_id;

  :NEW.is_recurring := CASE WHEN v_last IS NOT NULL AND v_last >= ADD_MONTHS(SYSDATE, -12)
                            THEN 'Y' ELSE 'N' END;
  v_prio := 'MEDIUM';
  IF :NEW.is_recurring = 'Y' THEN v_prio := 'HIGH'; END IF;
  IF v_status LIKE 'Non-Functional%' AND NVL(v_pop, 0) >= 500 THEN
    v_prio := CASE WHEN v_prio = 'HIGH' THEN 'CRITICAL' ELSE 'HIGH' END;
  END IF;
  :NEW.priority := v_prio;
  :NEW.status   := 'OPEN';
EXCEPTION WHEN NO_DATA_FOUND THEN
  RAISE_APPLICATION_ERROR(-20201, 'Water point not found: ' || :NEW.wpdx_id);
END;
/

-- AUTO 2: a new fault updates the water point's counters and, if it was
--   Functional, its status (no water / broken pump -> Non-Functional,
--   anything else -> Functional, needs repair).
CREATE OR REPLACE TRIGGER trg_rr_after_ins
AFTER INSERT ON repair_request
FOR EACH ROW
BEGIN
  UPDATE water_point
  SET    fault_count     = NVL(fault_count, 0) + 1,
         last_fault_date = SYSDATE,
         current_status  = CASE WHEN current_status = 'Functional'
                                THEN CASE WHEN :NEW.fault_type IN ('NO_WATER', 'PUMP_BROKEN')
                                          THEN 'Non-Functional'
                                          ELSE 'Functional, needs repair' END
                                ELSE current_status END,
         last_updated    = SYSDATE
  WHERE  wpdx_id = :NEW.wpdx_id;
END;
/

-- AUTO 3: guards the repair life cycle and fills the timestamps.
CREATE OR REPLACE TRIGGER trg_rr_lifecycle
BEFORE UPDATE ON repair_request
FOR EACH ROW
BEGIN
  IF :NEW.status <> :OLD.status THEN
    IF NOT (   (:OLD.status = 'OPEN'      AND :NEW.status IN ('ASSIGNED', 'REJECTED'))
            OR (:OLD.status = 'ASSIGNED'  AND :NEW.status = 'WORK_DONE')
            OR (:OLD.status = 'WORK_DONE' AND :NEW.status = 'CLOSED') ) THEN
      RAISE_APPLICATION_ERROR(-20206,
        'Invalid status change: ' || :OLD.status || ' to ' || :NEW.status);
    END IF;
    IF    :NEW.status = 'ASSIGNED'  THEN :NEW.assigned_at  := SYSDATE;
    ELSIF :NEW.status = 'WORK_DONE' THEN :NEW.work_done_at := SYSDATE;
    ELSE
      IF TRIM(:NEW.resolution_note) IS NULL THEN
        RAISE_APPLICATION_ERROR(-20204,
          'A resolution note is required to close or reject a request.');
      END IF;
      :NEW.closed_at := SYSDATE;
    END IF;
  END IF;
  -- rule 4: a recurring fault is a priority
  IF :NEW.is_recurring = 'Y' AND :NEW.priority IN ('LOW', 'MEDIUM') THEN
    RAISE_APPLICATION_ERROR(-20207, 'A recurring fault must stay HIGH or CRITICAL priority.');
  END IF;
END;
/

-- AUTO 4 (rule 3): closing a repair puts the water point back to Functional.
CREATE OR REPLACE TRIGGER trg_rr_close_sync
AFTER UPDATE OF status ON repair_request
FOR EACH ROW
WHEN (NEW.status = 'CLOSED' AND OLD.status <> 'CLOSED')
BEGIN
  UPDATE water_point
  SET    current_status = 'Functional', last_updated = SYSDATE
  WHERE  wpdx_id = :NEW.wpdx_id;
END;
/

-- AUTO 5: an alert is created when a water point becomes non-functional.
CREATE OR REPLACE TRIGGER trg_wp_alert
AFTER UPDATE OF current_status ON water_point
FOR EACH ROW
WHEN (NEW.current_status LIKE 'Non-Functional%' AND OLD.current_status NOT LIKE 'Non-Functional%')
BEGIN
  INSERT INTO alert (wpdx_id, alert_type, severity, message)
  VALUES (:NEW.wpdx_id, 'WENT_NON_FUNCTIONAL',
          CASE WHEN NVL(:NEW.local_population, 0) >= 500 THEN 'CRITICAL' ELSE 'WARNING' END,
          'Water point ' || :NEW.wpdx_id || ' is now ' || :NEW.current_status
          || ' (population served: ' || NVL(TO_CHAR(:NEW.local_population), 'unknown') || ').');
END;
/

-- RULE: a water point status can never change without a reason.
CREATE OR REPLACE TRIGGER trg_wp_status_guard
BEFORE UPDATE OF current_status ON water_point
FOR EACH ROW
WHEN (NEW.current_status <> OLD.current_status)
BEGIN
  IF pkg_repair.g_reason IS NULL THEN
    RAISE_APPLICATION_ERROR(-20208,
      'A water point status can only change with a reason. '
      || 'Use pkg_repair.update_status or a repair action.');
  END IF;
END;
/

-- HISTORY: every status change of a water point (who, what, when, why).
CREATE OR REPLACE TRIGGER trg_wp_status_history
AFTER UPDATE OF current_status ON water_point
FOR EACH ROW
WHEN (NEW.current_status <> OLD.current_status)
BEGIN
  INSERT INTO water_point_status_history (wpdx_id, old_status, new_status, reason, changed_by)
  VALUES (:NEW.wpdx_id, :OLD.current_status, :NEW.current_status,
          pkg_repair.g_reason, pkg_security.who);
END;
/

-- HISTORY: every change to a repair request.
CREATE OR REPLACE TRIGGER trg_rr_audit
AFTER INSERT OR UPDATE ON repair_request
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
BEGIN
  -- INSERTING/UPDATING are PL/SQL conditions: use them in IF, never inside a SQL statement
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

