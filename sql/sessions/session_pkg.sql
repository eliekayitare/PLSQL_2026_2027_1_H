-- sessions: the public API for running an Umuganda session.
-- Changes after a report is submitted are blocked by the reports module's
-- triggers; this module does not need to know about reports.

CREATE OR REPLACE PACKAGE ref_pkg AS
  -- Admin-managed reference data.
  FUNCTION add_material(p_actor_id NUMBER, p_name VARCHAR2, p_unit VARCHAR2) RETURN NUMBER;
  PROCEDURE add_challenge_type(p_actor_id NUMBER, p_code VARCHAR2, p_label VARCHAR2);
END ref_pkg;
/

CREATE OR REPLACE PACKAGE BODY ref_pkg AS
  FUNCTION add_material(p_actor_id NUMBER, p_name VARCHAR2, p_unit VARCHAR2) RETURN NUMBER IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN', 'MANAGE_REFERENCE_DATA');
    v_id    NUMBER;
  BEGIN
    IF TRIM(p_name) IS NULL OR TRIM(p_unit) IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'A material needs a name and a unit.');
    END IF;
    INSERT INTO material (name, unit) VALUES (TRIM(p_name), TRIM(p_unit)) RETURNING material_id INTO v_id;
    audit_pkg.ok(v_actor.user_id, 'ADD_MATERIAL', 'material ' || v_id, p_name);
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Material ' || p_name || ' already exists.');
  END;

  PROCEDURE add_challenge_type(p_actor_id NUMBER, p_code VARCHAR2, p_label VARCHAR2) IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN', 'MANAGE_REFERENCE_DATA');
  BEGIN
    IF NOT REGEXP_LIKE(p_code, '^[A-Z_]{3,20}$') OR TRIM(p_label) IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'A challenge type needs an UPPER_CASE code and a label.');
    END IF;
    INSERT INTO challenge_type (code, label) VALUES (p_code, TRIM(p_label));
    audit_pkg.ok(v_actor.user_id, 'ADD_CHALLENGE_TYPE', p_code, p_label);
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Challenge type ' || p_code || ' already exists.');
  END;
END ref_pkg;
/

CREATE OR REPLACE PACKAGE session_pkg AS
  -- Leader of the village (or admin) plans a session for today or later.
  FUNCTION plan_session(p_actor_id NUMBER, p_village_id NUMBER, p_session_date DATE) RETURN NUMBER;

  -- Rules 2 and 3: only the village leader, only on the scheduled date.
  PROCEDURE open_session(p_actor_id NUMBER, p_session_id NUMBER);
  PROCEDURE close_session(p_actor_id NUMBER, p_session_id NUMBER);

  -- Rules 1-4. Returns the resident scanned; every refusal is audited.
  FUNCTION scan_qr(p_actor_id NUMBER, p_session_id NUMBER, p_token VARCHAR2) RETURN NUMBER;

  FUNCTION add_task(p_actor_id NUMBER, p_session_id NUMBER, p_category VARCHAR2,
                    p_description VARCHAR2) RETURN NUMBER;
  PROCEDURE set_task_status(p_actor_id NUMBER, p_task_id NUMBER, p_status VARCHAR2);

  -- Rule 5: used may not exceed allocated.
  PROCEDURE record_material(p_actor_id NUMBER, p_session_id NUMBER, p_material_id NUMBER,
                            p_requested NUMBER, p_allocated NUMBER, p_used NUMBER);

  FUNCTION add_challenge(p_actor_id NUMBER, p_session_id NUMBER, p_code VARCHAR2,
                         p_description VARCHAR2 DEFAULT NULL) RETURN NUMBER;
END session_pkg;
/

CREATE OR REPLACE PACKAGE BODY session_pkg AS
  FUNCTION load_session(p_session_id NUMBER, p_lock BOOLEAN DEFAULT FALSE) RETURN umuganda_session%ROWTYPE IS
    s umuganda_session%ROWTYPE;
  BEGIN
    IF p_lock THEN
      SELECT * INTO s FROM umuganda_session WHERE session_id = p_session_id FOR UPDATE;
    ELSE
      SELECT * INTO s FROM umuganda_session WHERE session_id = p_session_id;
    END IF;
    RETURN s;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      err_pkg.raise_error(err_pkg.c_session_missing, 'No session with id ' || NVL(TO_CHAR(p_session_id), '(none)') || '.');
  END;

  -- The leader of this session's village, and nobody else.
  FUNCTION require_leader(p_actor_id NUMBER, s umuganda_session%ROWTYPE, p_action VARCHAR2)
    RETURN sec_pkg.t_user IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'VILLAGE_LEADER', p_action);
  BEGIN
    sec_pkg.require_village_scope(v_actor, s.village_id, p_action);
    RETURN v_actor;
  END;

  PROCEDURE require_not_closed(s umuganda_session%ROWTYPE) IS
  BEGIN
    IF s.status = 'CLOSED' THEN
      err_pkg.raise_error(err_pkg.c_session_not_open,
        'Session ' || s.session_id || ' is closed; nothing more can be added to it.');
    END IF;
  END;

  FUNCTION plan_session(p_actor_id NUMBER, p_village_id NUMBER, p_session_date DATE) RETURN NUMBER IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'VILLAGE_LEADER,ADMIN', 'PLAN_SESSION');
    v_id    NUMBER;
  BEGIN
    sec_pkg.require_village_scope(v_actor, p_village_id, 'PLAN_SESSION');
    IF p_session_date IS NULL OR TRUNC(p_session_date) < clock_pkg.today THEN
      err_pkg.raise_error(err_pkg.c_wrong_date, 'A session cannot be planned in the past.');
    END IF;
    INSERT INTO umuganda_session (village_id, session_date, created_by)
    VALUES (p_village_id, TRUNC(p_session_date), v_actor.user_id)
    RETURNING session_id INTO v_id;
    audit_pkg.ok(v_actor.user_id, 'PLAN_SESSION', 'session ' || v_id);
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      err_pkg.raise_error(err_pkg.c_session_exists,
        'Village ' || p_village_id || ' already has a session on ' || TO_CHAR(p_session_date, 'YYYY-MM-DD') || '.');
  END;

  PROCEDURE open_session(p_actor_id NUMBER, p_session_id NUMBER) IS
    s       umuganda_session%ROWTYPE := load_session(p_session_id, TRUE);
    v_actor sec_pkg.t_user := require_leader(p_actor_id, s, 'OPEN_SESSION');
  BEGIN
    IF s.status <> 'PLANNED' THEN
      err_pkg.raise_error(err_pkg.c_session_not_open, 'Session ' || s.session_id || ' is already ' || LOWER(s.status) || '.');
    ELSIF s.session_date <> clock_pkg.today THEN
      err_pkg.raise_error(err_pkg.c_wrong_date,
        'Session ' || s.session_id || ' is scheduled for ' || TO_CHAR(s.session_date, 'YYYY-MM-DD')
        || ' and can only be opened that day.');
    END IF;
    UPDATE umuganda_session SET status = 'OPEN', opened_by = v_actor.user_id, opened_at = clock_pkg.now
     WHERE session_id = s.session_id;
    audit_pkg.ok(v_actor.user_id, 'OPEN_SESSION', 'session ' || s.session_id);
  END;

  PROCEDURE close_session(p_actor_id NUMBER, p_session_id NUMBER) IS
    s       umuganda_session%ROWTYPE := load_session(p_session_id, TRUE);
    v_actor sec_pkg.t_user := require_leader(p_actor_id, s, 'CLOSE_SESSION');
  BEGIN
    IF s.status <> 'OPEN' THEN
      err_pkg.raise_error(err_pkg.c_session_not_open, 'Only an open session can be closed; session '
        || s.session_id || ' is ' || LOWER(s.status) || '.');
    END IF;
    UPDATE umuganda_session SET status = 'CLOSED', closed_at = clock_pkg.now WHERE session_id = s.session_id;
    audit_pkg.ok(v_actor.user_id, 'CLOSE_SESSION', 'session ' || s.session_id);
  END;

  FUNCTION scan_qr(p_actor_id NUMBER, p_session_id NUMBER, p_token VARCHAR2) RETURN NUMBER IS
    s         umuganda_session%ROWTYPE := load_session(p_session_id);
    v_actor   sec_pkg.t_user := require_leader(p_actor_id, s, 'SCAN_QR');
    q         qr_code%ROWTYPE;
    r         resident%ROWTYPE;
    v_account app_user.is_active%TYPE;
    v_seen    PLS_INTEGER;
    v_key     VARCHAR2(100) := 'session ' || p_session_id;

    PROCEDURE refuse(p_code PLS_INTEGER, p_message VARCHAR2) IS
    BEGIN
      audit_pkg.deny(v_actor.user_id, 'SCAN_QR', v_key, p_code, p_message);
    END;
  BEGIN
    IF s.status <> 'OPEN' THEN
      refuse(err_pkg.c_session_not_open, 'Session ' || s.session_id || ' is ' || LOWER(s.status)
             || '; attendance is recorded only while it is open.');
    ELSIF s.session_date <> clock_pkg.today THEN
      refuse(err_pkg.c_wrong_date, 'Session ' || s.session_id || ' was scheduled for '
             || TO_CHAR(s.session_date, 'YYYY-MM-DD') || '; attendance is recorded only on that date.');
    END IF;

    BEGIN
      SELECT * INTO q FROM qr_code WHERE token = TRIM(p_token);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        refuse(err_pkg.c_qr_invalid, 'This QR code is not recognised.');
    END;
    IF q.status = 'REVOKED' THEN
      refuse(err_pkg.c_qr_revoked, 'This QR code was replaced or revoked; ask for the current one.');
    ELSIF q.expires_on <= clock_pkg.today THEN
      refuse(err_pkg.c_qr_expired, 'This QR code expired on ' || TO_CHAR(q.expires_on, 'YYYY-MM-DD') || '.');
    END IF;

    SELECT * INTO r FROM resident WHERE resident_id = q.resident_id;
    IF r.user_id IS NOT NULL THEN
      SELECT is_active INTO v_account FROM app_user WHERE user_id = r.user_id;
    END IF;
    IF r.is_active <> 'Y' OR v_account = 'N' THEN
      refuse(err_pkg.c_resident_inactive, 'Resident ' || r.full_name || ' is inactive and cannot be recorded.');
    ELSIF r.village_id <> s.village_id THEN
      refuse(err_pkg.c_wrong_village, 'Resident ' || r.full_name || ' is registered in another village.');
    END IF;

    SELECT COUNT(*) INTO v_seen FROM attendance WHERE session_id = s.session_id AND resident_id = r.resident_id;
    IF v_seen > 0 THEN
      refuse(err_pkg.c_already_scanned, 'Resident ' || r.full_name || ' is already recorded for this session.');
    END IF;

    BEGIN
      INSERT INTO attendance (session_id, resident_id, qr_id, scanned_by, scanned_at)
      VALUES (s.session_id, r.resident_id, q.qr_id, v_actor.user_id, clock_pkg.now);
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN  -- two scanners at once
        refuse(err_pkg.c_already_scanned, 'Resident ' || r.full_name || ' is already recorded for this session.');
    END;
    RETURN r.resident_id;
  END;

  FUNCTION add_task(p_actor_id NUMBER, p_session_id NUMBER, p_category VARCHAR2,
                    p_description VARCHAR2) RETURN NUMBER IS
    s       umuganda_session%ROWTYPE := load_session(p_session_id);
    v_actor sec_pkg.t_user := require_leader(p_actor_id, s, 'ADD_TASK');
    v_id    NUMBER;
  BEGIN
    require_not_closed(s);
    IF TRIM(p_description) IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'A task needs a description.');
    END IF;
    INSERT INTO session_task (session_id, category, description, recorded_by, recorded_at)
    VALUES (s.session_id, UPPER(p_category), TRIM(p_description), v_actor.user_id, clock_pkg.now)
    RETURNING task_id INTO v_id;
    RETURN v_id;
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = -2290 THEN  -- check constraint: unknown category
        err_pkg.raise_error(err_pkg.c_bad_input, 'Unknown task category ' || p_category || '.');
      END IF;
      RAISE;
  END;

  PROCEDURE set_task_status(p_actor_id NUMBER, p_task_id NUMBER, p_status VARCHAR2) IS
    v_session NUMBER;
    s         umuganda_session%ROWTYPE;
    v_actor   sec_pkg.t_user;
  BEGIN
    BEGIN
      SELECT session_id INTO v_session FROM session_task WHERE task_id = p_task_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        err_pkg.raise_error(err_pkg.c_bad_input, 'No task with id ' || p_task_id || '.');
    END;
    s := load_session(v_session);
    v_actor := require_leader(p_actor_id, s, 'SET_TASK_STATUS');
    IF p_status NOT IN ('PLANNED', 'COMPLETED', 'NOT_DONE') OR p_status IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Task status must be PLANNED, COMPLETED or NOT_DONE.');
    END IF;
    IF s.status = 'PLANNED' AND p_status <> 'PLANNED' THEN
      err_pkg.raise_error(err_pkg.c_session_not_open, 'A task cannot be finished before its session opens.');
    END IF;
    UPDATE session_task SET status = p_status WHERE task_id = p_task_id;
  END;

  PROCEDURE record_material(p_actor_id NUMBER, p_session_id NUMBER, p_material_id NUMBER,
                            p_requested NUMBER, p_allocated NUMBER, p_used NUMBER) IS
    s       umuganda_session%ROWTYPE := load_session(p_session_id);
    v_actor sec_pkg.t_user := require_leader(p_actor_id, s, 'RECORD_MATERIAL');
    v_known PLS_INTEGER;
  BEGIN
    IF p_requested < 0 OR p_allocated < 0 OR p_used < 0
       OR p_requested IS NULL OR p_allocated IS NULL OR p_used IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Material quantities must be zero or more.');
    END IF;
    IF p_used > p_allocated THEN
      err_pkg.raise_error(err_pkg.c_over_allocation,
        'Used ' || p_used || ' but only ' || p_allocated || ' were allocated to session ' || p_session_id || '.');
    END IF;
    SELECT COUNT(*) INTO v_known FROM material WHERE material_id = p_material_id;
    IF v_known = 0 THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'No material with id ' || p_material_id || '.');
    END IF;
    MERGE INTO session_material t
    USING (SELECT s.session_id sid, p_material_id mid FROM dual) x
       ON (t.session_id = x.sid AND t.material_id = x.mid)
     WHEN MATCHED THEN UPDATE SET qty_requested = p_requested, qty_allocated = p_allocated, qty_used = p_used
     WHEN NOT MATCHED THEN INSERT (session_id, material_id, qty_requested, qty_allocated, qty_used)
                           VALUES (x.sid, x.mid, p_requested, p_allocated, p_used);
  END;

  FUNCTION add_challenge(p_actor_id NUMBER, p_session_id NUMBER, p_code VARCHAR2,
                         p_description VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
    s       umuganda_session%ROWTYPE := load_session(p_session_id);
    v_actor sec_pkg.t_user := require_leader(p_actor_id, s, 'ADD_CHALLENGE');
    v_known PLS_INTEGER;
    v_id    NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_known FROM challenge_type WHERE code = p_code;
    IF v_known = 0 THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Unknown challenge type ' || NVL(p_code, '(none)') || '.');
    END IF;
    INSERT INTO session_challenge (session_id, challenge_code, description, recorded_by, recorded_at)
    VALUES (s.session_id, p_code, TRIM(p_description), v_actor.user_id, clock_pkg.now)
    RETURNING challenge_id INTO v_id;
    RETURN v_id;
  END;
END session_pkg;
/
