-- reports: submitting, approving and rejecting session reports (rule 6), and
-- the triggers that freeze a session once its report is in review.

CREATE OR REPLACE PACKAGE report_pkg AS
  -- Village leader, after the session is closed with attendance, at least one
  -- task and materials recorded. A rejected report may be submitted again.
  PROCEDURE submit_report(p_actor_id NUMBER, p_session_id NUMBER, p_summary VARCHAR2);

  -- Sector or district officer over the village. Officers cannot edit attendance.
  PROCEDURE approve_report(p_actor_id NUMBER, p_session_id NUMBER, p_note VARCHAR2 DEFAULT NULL);
  PROCEDURE reject_report(p_actor_id NUMBER, p_session_id NUMBER, p_note VARCHAR2);

  -- Raises c_report_locked when the session's report is submitted or approved.
  -- Called by the triggers below.
  PROCEDURE assert_editable(p_session_id NUMBER);

  -- What is still missing before the report can be submitted, or NULL.
  FUNCTION missing_items(p_session_id NUMBER) RETURN VARCHAR2;
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
  FUNCTION load_session(p_session_id NUMBER) RETURN umuganda_session%ROWTYPE IS
    s umuganda_session%ROWTYPE;
  BEGIN
    SELECT * INTO s FROM umuganda_session WHERE session_id = p_session_id;
    RETURN s;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      err_pkg.raise_error(err_pkg.c_session_missing, 'No session with id ' || NVL(TO_CHAR(p_session_id), '(none)') || '.');
  END;

  FUNCTION report_status(p_session_id NUMBER) RETURN VARCHAR2 IS
    v session_report.status%TYPE;
  BEGIN
    SELECT status INTO v FROM session_report WHERE session_id = p_session_id;
    RETURN v;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END;

  PROCEDURE assert_editable(p_session_id NUMBER) IS
    v session_report.status%TYPE := report_status(p_session_id);
  BEGIN
    IF v = 'APPROVED' THEN
      err_pkg.raise_error(err_pkg.c_report_locked,
        'The report for session ' || p_session_id || ' is approved and can no longer be changed.');
    ELSIF v = 'SUBMITTED' THEN
      err_pkg.raise_error(err_pkg.c_report_locked,
        'The report for session ' || p_session_id || ' is under review; wait for approval or rejection.');
    END IF;
  END;

  FUNCTION missing_items(p_session_id NUMBER) RETURN VARCHAR2 IS
    v_att  PLS_INTEGER;
    v_task PLS_INTEGER;
    v_mat  PLS_INTEGER;
    v_out  VARCHAR2(200);
  BEGIN
    SELECT (SELECT COUNT(*) FROM attendance WHERE session_id = p_session_id),
           (SELECT COUNT(*) FROM session_task WHERE session_id = p_session_id),
           (SELECT COUNT(*) FROM session_material WHERE session_id = p_session_id)
      INTO v_att, v_task, v_mat FROM dual;
    IF v_att = 0 THEN v_out := v_out || ', attendance'; END IF;
    IF v_task = 0 THEN v_out := v_out || ', at least one task'; END IF;
    IF v_mat = 0 THEN v_out := v_out || ', materials'; END IF;
    RETURN LTRIM(v_out, ', ');
  END;

  PROCEDURE submit_report(p_actor_id NUMBER, p_session_id NUMBER, p_summary VARCHAR2) IS
    s         umuganda_session%ROWTYPE := load_session(p_session_id);
    v_actor   sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'VILLAGE_LEADER', 'SUBMIT_REPORT');
    v_status  session_report.status%TYPE;
    v_missing VARCHAR2(200);
    v_lock    NUMBER;
  BEGIN
    sec_pkg.require_village_scope(v_actor, s.village_id, 'SUBMIT_REPORT');
    -- Lock the session so two submissions cannot race.
    SELECT session_id INTO v_lock FROM umuganda_session WHERE session_id = p_session_id FOR UPDATE;
    SELECT MAX(status) INTO v_status FROM session_report WHERE session_id = p_session_id;
    IF v_status IN ('SUBMITTED', 'APPROVED') THEN
      err_pkg.raise_error(err_pkg.c_report_state,
        'The report for session ' || p_session_id || ' is already ' || LOWER(v_status) || '.');
    END IF;
    IF s.status <> 'CLOSED' THEN
      err_pkg.raise_error(err_pkg.c_report_incomplete, 'Close session ' || p_session_id || ' before submitting its report.');
    END IF;
    v_missing := missing_items(p_session_id);
    IF v_missing IS NOT NULL THEN
      err_pkg.raise_error(err_pkg.c_report_incomplete,
        'The report for session ' || p_session_id || ' cannot be submitted yet: record ' || v_missing || ' first.');
    END IF;

    IF v_status IS NULL THEN
      INSERT INTO session_report (session_id, status, summary, submitted_by, submitted_at)
      VALUES (p_session_id, 'SUBMITTED', p_summary, v_actor.user_id, clock_pkg.now);
    ELSE
      UPDATE session_report
         SET status = 'SUBMITTED', summary = p_summary, submitted_by = v_actor.user_id,
             submitted_at = clock_pkg.now, reviewed_by = NULL, reviewed_at = NULL, review_note = NULL
       WHERE session_id = p_session_id;
    END IF;
    audit_pkg.ok(v_actor.user_id, 'SUBMIT_REPORT', 'session ' || p_session_id);
  END;

  PROCEDURE review(p_actor_id NUMBER, p_session_id NUMBER, p_to VARCHAR2, p_note VARCHAR2) IS
    v_action VARCHAR2(20) := CASE p_to WHEN 'APPROVED' THEN 'APPROVE_REPORT' ELSE 'REJECT_REPORT' END;
    s        umuganda_session%ROWTYPE := load_session(p_session_id);
    v_actor  sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'AREA_OFFICER', v_action);
    v_status session_report.status%TYPE;
    v_lock   NUMBER;
  BEGIN
    sec_pkg.require_village_scope(v_actor, s.village_id, v_action);
    SELECT session_id INTO v_lock FROM umuganda_session WHERE session_id = p_session_id FOR UPDATE;
    SELECT MAX(status) INTO v_status FROM session_report WHERE session_id = p_session_id;
    IF v_status IS NULL OR v_status <> 'SUBMITTED' THEN
      err_pkg.raise_error(err_pkg.c_report_state,
        'Only a submitted report can be reviewed; session ' || p_session_id || ' has '
        || CASE WHEN v_status IS NULL THEN 'no report' ELSE 'a report that is ' || LOWER(v_status) END || '.');
    END IF;
    IF p_to = 'REJECTED' AND TRIM(p_note) IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Say why the report is rejected.');
    END IF;
    UPDATE session_report
       SET status = p_to, reviewed_by = v_actor.user_id, reviewed_at = clock_pkg.now, review_note = p_note
     WHERE session_id = p_session_id;
    audit_pkg.ok(v_actor.user_id, v_action, 'session ' || p_session_id);
  END;

  PROCEDURE approve_report(p_actor_id NUMBER, p_session_id NUMBER, p_note VARCHAR2 DEFAULT NULL) IS
  BEGIN
    review(p_actor_id, p_session_id, 'APPROVED', p_note);
  END;

  PROCEDURE reject_report(p_actor_id NUMBER, p_session_id NUMBER, p_note VARCHAR2) IS
  BEGIN
    review(p_actor_id, p_session_id, 'REJECTED', p_note);
  END;
END report_pkg;
/

-- An approved report never changes or disappears.
CREATE OR REPLACE TRIGGER session_report_lock_trg
BEFORE UPDATE OR DELETE ON session_report
FOR EACH ROW
WHEN (old.status = 'APPROVED')
BEGIN
  err_pkg.raise_error(err_pkg.c_report_locked,
    'The report for session ' || :old.session_id || ' is approved and can no longer be changed.');
END;
/

-- Nothing recorded in a session changes while its report is in review or approved,
-- whichever path the change takes (packages or direct DML).
CREATE OR REPLACE TRIGGER attendance_lock_trg
BEFORE INSERT OR UPDATE OR DELETE ON attendance FOR EACH ROW
BEGIN
  report_pkg.assert_editable(COALESCE(:new.session_id, :old.session_id));
  IF UPDATING AND :new.session_id <> :old.session_id THEN
    report_pkg.assert_editable(:old.session_id);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER session_task_lock_trg
BEFORE INSERT OR UPDATE OR DELETE ON session_task FOR EACH ROW
BEGIN
  report_pkg.assert_editable(COALESCE(:new.session_id, :old.session_id));
  IF UPDATING AND :new.session_id <> :old.session_id THEN
    report_pkg.assert_editable(:old.session_id);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER session_material_lock_trg
BEFORE INSERT OR UPDATE OR DELETE ON session_material FOR EACH ROW
BEGIN
  report_pkg.assert_editable(COALESCE(:new.session_id, :old.session_id));
  IF UPDATING AND :new.session_id <> :old.session_id THEN
    report_pkg.assert_editable(:old.session_id);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER session_challenge_lock_trg
BEFORE INSERT OR UPDATE OR DELETE ON session_challenge FOR EACH ROW
BEGIN
  report_pkg.assert_editable(COALESCE(:new.session_id, :old.session_id));
  IF UPDATING AND :new.session_id <> :old.session_id THEN
    report_pkg.assert_editable(:old.session_id);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER session_lock_trg
BEFORE UPDATE OR DELETE ON umuganda_session FOR EACH ROW
BEGIN
  report_pkg.assert_editable(:old.session_id);
END;
/
