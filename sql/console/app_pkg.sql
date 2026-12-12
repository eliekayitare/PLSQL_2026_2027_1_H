-- console: the way people use the system (brief option B). One procedure per
-- user action, run from SQL Developer or SQL*Plus with SERVEROUTPUT on, e.g.
--   EXEC app.leader_scan('leader.v123', 'UMG1-...');
-- Each call acts as the named account, commits when it succeeds, and when a
-- rule stops it, undoes its work and prints the reason in plain words.

CREATE OR REPLACE PACKAGE app AS
  ------------------------------------------------------------ administrator
  PROCEDURE admin_create_user(p_admin VARCHAR2, p_username VARCHAR2, p_full_name VARCHAR2, p_role VARCHAR2,
                              p_village_id NUMBER DEFAULT NULL, p_sector_id NUMBER DEFAULT NULL,
                              p_district_id NUMBER DEFAULT NULL);
  PROCEDURE admin_set_active(p_admin VARCHAR2, p_username VARCHAR2, p_active VARCHAR2);
  PROCEDURE admin_add_material(p_admin VARCHAR2, p_name VARCHAR2, p_unit VARCHAR2);
  PROCEDURE admin_load_report(p_admin VARCHAR2);
  PROCEDURE admin_history(p_admin VARCHAR2, p_table VARCHAR2, p_key VARCHAR2);

  ----------------------------------------------------------- village leader
  PROCEDURE leader_register_resident(p_leader VARCHAR2, p_national_id VARCHAR2, p_full_name VARCHAR2,
                                     p_gender VARCHAR2, p_birth_date DATE);
  PROCEDURE leader_issue_card(p_leader VARCHAR2, p_resident_id NUMBER);
  PROCEDURE leader_plan_session(p_leader VARCHAR2, p_date DATE);
  PROCEDURE leader_open_session(p_leader VARCHAR2);
  PROCEDURE leader_scan(p_leader VARCHAR2, p_token VARCHAR2);
  PROCEDURE leader_add_task(p_leader VARCHAR2, p_category VARCHAR2, p_description VARCHAR2);
  PROCEDURE leader_task_result(p_leader VARCHAR2, p_task_id NUMBER, p_done VARCHAR2);
  -- p_session_id is only needed to correct an earlier session, for example
  -- after its report was sent back; the procedure says so when it is.
  PROCEDURE leader_record_material(p_leader VARCHAR2, p_material VARCHAR2, p_requested NUMBER,
                                   p_allocated NUMBER, p_used NUMBER, p_session_id NUMBER DEFAULT NULL);
  PROCEDURE leader_add_challenge(p_leader VARCHAR2, p_code VARCHAR2, p_description VARCHAR2 DEFAULT NULL,
                                 p_session_id NUMBER DEFAULT NULL);
  -- Closes the open session, also one left open on an earlier day.
  PROCEDURE leader_close_session(p_leader VARCHAR2);
  PROCEDURE leader_submit_report(p_leader VARCHAR2, p_session_id NUMBER, p_summary VARCHAR2);

  ------------------------------------------------------------------ officer
  PROCEDURE officer_pending_reports(p_officer VARCHAR2);
  PROCEDURE officer_approve(p_officer VARCHAR2, p_session_id NUMBER, p_note VARCHAR2 DEFAULT NULL);
  PROCEDURE officer_reject(p_officer VARCHAR2, p_session_id NUMBER, p_note VARCHAR2);
  PROCEDURE officer_dashboard(p_officer VARCHAR2, p_month DATE DEFAULT NULL);
  PROCEDURE officer_absentees(p_officer VARCHAR2);
  PROCEDURE officer_forecast(p_officer VARCHAR2);

  ---------------------------------------------------------------- resident
  PROCEDURE resident_my_card(p_resident VARCHAR2);
  PROCEDURE resident_my_attendance(p_resident VARCHAR2);
  PROCEDURE resident_my_sessions(p_resident VARCHAR2);

  -------------------------------------------------------------- everyone
  PROCEDURE my_alerts(p_username VARCHAR2);
  -- The six questions from the proposal, answered for the caller's area.
  PROCEDURE answers(p_username VARCHAR2);

  -- Rehearsal mode for demos: nothing is committed, and the caller rolls
  -- back at the end. A refused call needs no undo here because the packages
  -- check before they write (the random-walk test verifies that).
  PROCEDURE set_dry_run(p_on BOOLEAN);
END app;
/

CREATE OR REPLACE PACKAGE BODY app AS
  g_dry_run BOOLEAN := FALSE;

  PROCEDURE set_dry_run(p_on BOOLEAN) IS
  BEGIN
    g_dry_run := p_on;
  END;

  PROCEDURE say(p VARCHAR2) IS BEGIN DBMS_OUTPUT.PUT_LINE(p); END;
  PROCEDURE done(p VARCHAR2) IS
  BEGIN
    IF NOT g_dry_run THEN COMMIT; END IF;
    say('OK  ' || p);
  END;
  PROCEDURE head(p VARCHAR2) IS BEGIN say(''); say(p); say(RPAD('-', LENGTH(p), '-')); END;

  -- Prints the refusal and undoes the call's work. Rule errors are shown
  -- without the ORA- prefix; anything else is shown as unexpected.
  PROCEDURE refused(p_action VARCHAR2) IS
    v_code PLS_INTEGER := SQLCODE;
    -- First line only: errors raised in triggers carry the call stack after it.
    v_msg  VARCHAR2(1000) := REGEXP_SUBSTR(SQLERRM, '^[^' || CHR(10) || ']*');
  BEGIN
    IF NOT g_dry_run THEN ROLLBACK; END IF;
    IF err_pkg.is_rule_error(v_code) THEN
      say('NO  ' || p_action || ' refused - ' || err_pkg.label(v_code) || ': '
          || REGEXP_REPLACE(v_msg, '^ORA-[0-9]+: ', ''));
    ELSE
      say('NO  ' || p_action || ' failed unexpectedly: ' || v_msg);
    END IF;
  END;

  FUNCTION user_id_of(p_username VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT user_id INTO v FROM app_user WHERE username = LOWER(TRIM(p_username));
    RETURN v;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      err_pkg.raise_error(err_pkg.c_unknown_user, 'There is no account called "' || p_username || '".');
  END;

  FUNCTION user_row(p_username VARCHAR2) RETURN app_user%ROWTYPE IS
    u    app_user%ROWTYPE;
    v_id NUMBER := user_id_of(p_username);
  BEGIN
    SELECT * INTO u FROM app_user WHERE user_id = v_id;
    RETURN u;
  END;

  -- Today's session of the leader's village; otherwise (when allowed) the
  -- next one not yet closed. The role is checked first, so a non-leader is
  -- told it is not their job rather than that there is no session.
  FUNCTION leader_session(p_leader VARCHAR2, p_today_only BOOLEAN) RETURN NUMBER IS
    u app_user%ROWTYPE := user_row(p_leader);
    x sec_pkg.t_user := sec_pkg.require_role(u.user_id, 'VILLAGE_LEADER', 'RUN_A_SESSION');
    v NUMBER;
  BEGIN
    SELECT MAX(session_id) INTO v FROM umuganda_session
     WHERE village_id = u.village_id AND session_date = clock_pkg.today;
    IF v IS NULL AND NOT p_today_only THEN
      SELECT MIN(session_id) KEEP (DENSE_RANK FIRST ORDER BY session_date) INTO v
        FROM umuganda_session
       WHERE village_id = u.village_id AND session_date > clock_pkg.today AND status <> 'CLOSED';
    END IF;
    IF v IS NULL THEN
      err_pkg.raise_error(err_pkg.c_session_missing,
        CASE WHEN p_today_only THEN 'Your village has no session today.'
             ELSE 'Your village has no upcoming session; plan one first.' END);
    END IF;
    RETURN v;
  END;

  -- The session a material or challenge belongs to. Named by the caller, or
  -- today's; otherwise the earlier session whose report is unsent or was sent
  -- back, or the next one. When both exist the leader must say which, so a
  -- correction can never land in next month's session.
  FUNCTION session_to_record(p_leader VARCHAR2, p_session_id NUMBER) RETURN NUMBER IS
    u         app_user%ROWTYPE := user_row(p_leader);
    x         sec_pkg.t_user := sec_pkg.require_role(u.user_id, 'VILLAGE_LEADER', 'RUN_A_SESSION');
    v_today   NUMBER;
    v_earlier NUMBER;
    v_next    NUMBER;
  BEGIN
    IF p_session_id IS NOT NULL THEN
      RETURN p_session_id;  -- session_pkg checks that it is in the leader's village
    END IF;
    SELECT MAX(CASE WHEN s.session_date = clock_pkg.today THEN s.session_id END),
           MAX(CASE WHEN s.session_date < clock_pkg.today AND s.status <> 'PLANNED'
                     AND NVL(r.status, 'REJECTED') = 'REJECTED' THEN s.session_id END)
             KEEP (DENSE_RANK LAST ORDER BY CASE WHEN s.session_date < clock_pkg.today AND s.status <> 'PLANNED'
                     AND NVL(r.status, 'REJECTED') = 'REJECTED' THEN s.session_date END NULLS FIRST),
           MAX(CASE WHEN s.session_date > clock_pkg.today THEN s.session_id END)
             KEEP (DENSE_RANK FIRST ORDER BY CASE WHEN s.session_date > clock_pkg.today THEN s.session_date END NULLS LAST)
      INTO v_today, v_earlier, v_next
      FROM umuganda_session s LEFT JOIN session_report r ON r.session_id = s.session_id
     WHERE s.village_id = u.village_id;
    IF v_today IS NULL AND v_earlier IS NOT NULL AND v_next IS NOT NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Which session? Add p_session_id => ' || v_earlier
        || ' to correct the last one, or p_session_id => ' || v_next || ' for the next one.');
    END IF;
    IF COALESCE(v_today, v_earlier, v_next) IS NULL THEN
      err_pkg.raise_error(err_pkg.c_session_missing, 'Your village has no session to record this in; plan one first.');
    END IF;
    RETURN COALESCE(v_today, v_earlier, v_next);
  END;

  -- The session to close: the oldest one still open, whatever its date.
  FUNCTION session_to_close(p_leader VARCHAR2) RETURN NUMBER IS
    u app_user%ROWTYPE := user_row(p_leader);
    x sec_pkg.t_user := sec_pkg.require_role(u.user_id, 'VILLAGE_LEADER', 'CLOSE_SESSION');
    v NUMBER;
  BEGIN
    SELECT MIN(session_id) KEEP (DENSE_RANK FIRST ORDER BY session_date) INTO v
      FROM umuganda_session WHERE village_id = u.village_id AND status = 'OPEN';
    IF v IS NULL THEN
      err_pkg.raise_error(err_pkg.c_session_not_open, 'Your village has no open session to close.');
    END IF;
    RETURN v;
  END;

  FUNCTION session_label(p_session_id NUMBER) RETURN VARCHAR2 IS
    v_date DATE;
  BEGIN
    SELECT session_date INTO v_date FROM umuganda_session WHERE session_id = p_session_id;
    RETURN 'session ' || p_session_id || ' of ' || TO_CHAR(v_date, 'YYYY-MM-DD');
  END;

  ------------------------------------------------------------ administrator
  PROCEDURE admin_create_user(p_admin VARCHAR2, p_username VARCHAR2, p_full_name VARCHAR2, p_role VARCHAR2,
                              p_village_id NUMBER DEFAULT NULL, p_sector_id NUMBER DEFAULT NULL,
                              p_district_id NUMBER DEFAULT NULL) IS
    v NUMBER;
  BEGIN
    v := identity_pkg.create_user(user_id_of(p_admin), LOWER(TRIM(p_username)), p_full_name, UPPER(p_role),
                                  p_village_id, p_sector_id, p_district_id);
    done('Account ' || LOWER(TRIM(p_username)) || ' created as ' || UPPER(p_role) || ' (id ' || v || ').');
  EXCEPTION WHEN OTHERS THEN refused('Create account');
  END;

  PROCEDURE admin_set_active(p_admin VARCHAR2, p_username VARCHAR2, p_active VARCHAR2) IS
  BEGIN
    identity_pkg.set_user_active(user_id_of(p_admin), user_id_of(p_username), UPPER(p_active) IN ('Y', 'YES', 'TRUE'));
    done('Account ' || p_username || CASE WHEN UPPER(p_active) IN ('Y', 'YES', 'TRUE') THEN ' activated.' ELSE ' deactivated.' END);
  EXCEPTION WHEN OTHERS THEN refused('Change account');
  END;

  PROCEDURE admin_add_material(p_admin VARCHAR2, p_name VARCHAR2, p_unit VARCHAR2) IS
    v NUMBER;
  BEGIN
    v := ref_pkg.add_material(user_id_of(p_admin), p_name, p_unit);
    done('Material ' || p_name || ' added (id ' || v || ').');
  EXCEPTION WHEN OTHERS THEN refused('Add material');
  END;

  PROCEDURE admin_load_report(p_admin VARCHAR2) IS
    u sec_pkg.t_user;
  BEGIN
    u := sec_pkg.require_role(user_id_of(p_admin), 'ADMIN', 'VIEW_LOAD_REPORT');
    geo_pkg.print_load_report;
    head('Sample of rejected rows');
    FOR r IN (SELECT source, line_no, reason FROM stg_reject ORDER BY source DESC, line_no FETCH FIRST 8 ROWS ONLY) LOOP
      say(RPAD(r.source, 9) || ' line ' || LPAD(r.line_no, 6) || '  ' || r.reason);
    END LOOP;
  EXCEPTION WHEN OTHERS THEN refused('Load report');
  END;

  PROCEDURE admin_history(p_admin VARCHAR2, p_table VARCHAR2, p_key VARCHAR2) IS
    u sec_pkg.t_user;
  BEGIN
    u := sec_pkg.require_role(user_id_of(p_admin), 'ADMIN', 'VIEW_HISTORY');
    head('History of ' || UPPER(TRIM(p_table)) || ' ' || TRIM(p_key));
    FOR r IN (SELECT h.changed_at, h.operation, h.details, NVL(a.username, h.db_user) who
                FROM change_history h LEFT JOIN app_user a ON a.user_id = h.actor_id
               WHERE h.table_name = UPPER(TRIM(p_table)) AND h.row_key = TRIM(p_key) ORDER BY h.history_id) LOOP
      say(TO_CHAR(r.changed_at, 'YYYY-MM-DD HH24:MI') || '  ' || RPAD(r.who, 16) || RPAD(r.operation, 7) || r.details);
    END LOOP;
  EXCEPTION WHEN OTHERS THEN refused('History');
  END;

  ----------------------------------------------------------- village leader
  PROCEDURE leader_register_resident(p_leader VARCHAR2, p_national_id VARCHAR2, p_full_name VARCHAR2,
                                     p_gender VARCHAR2, p_birth_date DATE) IS
    u app_user%ROWTYPE;
    v NUMBER;
  BEGIN
    u := user_row(p_leader);
    v := identity_pkg.register_resident(u.user_id, p_national_id, p_full_name, UPPER(p_gender), p_birth_date, u.village_id);
    done('Resident ' || p_full_name || ' registered (id ' || v || '). Issue a card with leader_issue_card.');
  EXCEPTION WHEN OTHERS THEN refused('Register resident');
  END;

  PROCEDURE leader_issue_card(p_leader VARCHAR2, p_resident_id NUMBER) IS
    v VARCHAR2(64);
  BEGIN
    v := identity_pkg.issue_qr(user_id_of(p_leader), p_resident_id);
    done('New card for resident ' || p_resident_id || '. QR text: ' || v);
  EXCEPTION WHEN OTHERS THEN refused('Issue card');
  END;

  PROCEDURE leader_plan_session(p_leader VARCHAR2, p_date DATE) IS
    u app_user%ROWTYPE;
    v NUMBER;
  BEGIN
    u := user_row(p_leader);
    v := session_pkg.plan_session(u.user_id, u.village_id, p_date);
    done('Session ' || v || ' planned for ' || TO_CHAR(p_date, 'Dy DD Mon YYYY') || '.');
  EXCEPTION WHEN OTHERS THEN refused('Plan session');
  END;

  PROCEDURE leader_open_session(p_leader VARCHAR2) IS
    s NUMBER;
  BEGIN
    s := leader_session(p_leader, TRUE);
    session_pkg.open_session(user_id_of(p_leader), s);
    done('Session ' || s || ' is open. Scan cards with leader_scan.');
  EXCEPTION WHEN OTHERS THEN refused('Open session');
  END;

  PROCEDURE leader_scan(p_leader VARCHAR2, p_token VARCHAR2) IS
    s NUMBER;
    r NUMBER;
    v_name resident.full_name%TYPE;
    v_count NUMBER;
  BEGIN
    s := leader_session(p_leader, TRUE);
    r := session_pkg.scan_qr(user_id_of(p_leader), s, p_token);
    SELECT full_name INTO v_name FROM resident WHERE resident_id = r;
    SELECT attended_count INTO v_count FROM umuganda_session WHERE session_id = s;
    done(v_name || ' recorded. ' || v_count || ' present so far.');
  EXCEPTION
    -- Named exceptions let the most common refusals get a specific hint.
    WHEN err_pkg.e_qr_expired OR err_pkg.e_qr_revoked THEN
      refused('Scan');
      say('    Hint: issue a new card with leader_issue_card, then scan again.');
    WHEN err_pkg.e_already_scanned THEN
      refused('Scan');
      say('    Nothing to do: this person is already counted.');
    WHEN OTHERS THEN refused('Scan');
  END;

  PROCEDURE leader_add_task(p_leader VARCHAR2, p_category VARCHAR2, p_description VARCHAR2) IS
    s NUMBER;
    v NUMBER;
  BEGIN
    s := leader_session(p_leader, FALSE);
    v := session_pkg.add_task(user_id_of(p_leader), s, p_category, p_description);
    done('Task ' || v || ' added to session ' || s || '.');
  EXCEPTION WHEN OTHERS THEN refused('Add task');
  END;

  PROCEDURE leader_task_result(p_leader VARCHAR2, p_task_id NUMBER, p_done VARCHAR2) IS
  BEGIN
    session_pkg.set_task_status(user_id_of(p_leader), p_task_id,
      CASE WHEN UPPER(p_done) IN ('Y', 'YES') THEN 'COMPLETED' ELSE 'NOT_DONE' END);
    done('Task ' || p_task_id || CASE WHEN UPPER(p_done) IN ('Y', 'YES') THEN ' completed.' ELSE ' not done.' END);
  EXCEPTION WHEN OTHERS THEN refused('Task result');
  END;

  PROCEDURE leader_record_material(p_leader VARCHAR2, p_material VARCHAR2, p_requested NUMBER,
                                   p_allocated NUMBER, p_used NUMBER, p_session_id NUMBER DEFAULT NULL) IS
    s NUMBER;
    m NUMBER;
  BEGIN
    s := session_to_record(p_leader, p_session_id);
    SELECT MAX(material_id) INTO m FROM material WHERE UPPER(name) = UPPER(TRIM(p_material));
    IF m IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Unknown material "' || p_material || '".');
    END IF;
    session_pkg.record_material(user_id_of(p_leader), s, m, p_requested, p_allocated, p_used);
    done(p_material || ': requested ' || p_requested || ', allocated ' || p_allocated || ', used ' || p_used
         || ' (' || session_label(s) || ').');
  EXCEPTION WHEN OTHERS THEN refused('Record material');
  END;

  PROCEDURE leader_add_challenge(p_leader VARCHAR2, p_code VARCHAR2, p_description VARCHAR2 DEFAULT NULL,
                                 p_session_id NUMBER DEFAULT NULL) IS
    s NUMBER;
    v NUMBER;
  BEGIN
    s := session_to_record(p_leader, p_session_id);
    v := session_pkg.add_challenge(user_id_of(p_leader), s, UPPER(p_code), p_description);
    done('Challenge recorded for ' || session_label(s) || '.');
  EXCEPTION WHEN OTHERS THEN refused('Add challenge');
  END;

  PROCEDURE leader_close_session(p_leader VARCHAR2) IS
    s NUMBER;
    n NUMBER;
  BEGIN
    s := session_to_close(p_leader);
    session_pkg.close_session(user_id_of(p_leader), s);
    SELECT attended_count INTO n FROM umuganda_session WHERE session_id = s;
    done('Session ' || s || ' closed with ' || n || ' present. Submit the report with leader_submit_report.');
  EXCEPTION WHEN OTHERS THEN refused('Close session');
  END;

  PROCEDURE leader_submit_report(p_leader VARCHAR2, p_session_id NUMBER, p_summary VARCHAR2) IS
  BEGIN
    report_pkg.submit_report(user_id_of(p_leader), p_session_id, p_summary);
    done('Report for session ' || p_session_id || ' submitted for review.');
  EXCEPTION WHEN OTHERS THEN refused('Submit report');
  END;

  ------------------------------------------------------------------ officer
  PROCEDURE officer_pending_reports(p_officer VARCHAR2) IS
    cur SYS_REFCURSOR;
    v_sid NUMBER; v_date DATE; v_d VARCHAR2(60); v_s VARCHAR2(60); v_c VARCHAR2(60); v_v VARCHAR2(80);
    v_at TIMESTAMP WITH TIME ZONE;
    n NUMBER := 0;
  BEGIN
    cur := dashboard_pkg.pending_reports(user_id_of(p_officer));
    head('Reports waiting for you');
    LOOP
      FETCH cur INTO v_sid, v_date, v_d, v_s, v_c, v_v, v_at;
      EXIT WHEN cur%NOTFOUND;
      n := n + 1;
      say(LPAD(v_sid, 7) || '  ' || TO_CHAR(v_date, 'YYYY-MM-DD') || '  ' || v_s || ' / ' || v_c || ' / ' || v_v);
    END LOOP;
    CLOSE cur;
    say(n || ' report(s).');
  EXCEPTION WHEN OTHERS THEN refused('Pending reports');
  END;

  PROCEDURE officer_approve(p_officer VARCHAR2, p_session_id NUMBER, p_note VARCHAR2 DEFAULT NULL) IS
  BEGIN
    report_pkg.approve_report(user_id_of(p_officer), p_session_id, p_note);
    done('Report ' || p_session_id || ' approved. It can no longer be changed.');
  EXCEPTION WHEN OTHERS THEN refused('Approve report');
  END;

  PROCEDURE officer_reject(p_officer VARCHAR2, p_session_id NUMBER, p_note VARCHAR2) IS
  BEGIN
    report_pkg.reject_report(user_id_of(p_officer), p_session_id, p_note);
    done('Report ' || p_session_id || ' sent back to the village leader.');
  EXCEPTION WHEN OTHERS THEN refused('Reject report');
  END;

  PROCEDURE officer_dashboard(p_officer VARCHAR2, p_month DATE DEFAULT NULL) IS
    cur SYS_REFCURSOR;
    r v_attendance_rate%ROWTYPE;
  BEGIN
    cur := dashboard_pkg.attendance(user_id_of(p_officer), p_month);
    head('Attendance rate by area' || CASE WHEN p_month IS NOT NULL THEN ', ' || TO_CHAR(p_month, 'Mon YYYY') END);
    say(RPAD('Month', 9) || RPAD('Level', 10) || RPAD('Area', 34) || LPAD('Came', 7) || LPAD('Expected', 10) || LPAD('Rate', 8));
    LOOP
      FETCH cur INTO r;
      EXIT WHEN cur%NOTFOUND;
      CONTINUE WHEN r.area_level IN ('VILLAGE', 'CELL') AND p_month IS NULL;
      say(RPAD(TO_CHAR(r.month, 'YYYY-MM'), 9) || RPAD(r.area_level, 10)
          || RPAD(SUBSTR(NVL(r.village, NVL(r.cell, NVL(r.sector, NVL(r.district, 'Rwanda')))), 1, 33), 34)
          || LPAD(r.attended, 7) || LPAD(r.expected, 10) || LPAD(TO_CHAR(r.rate_pct, 'FM990.0') || '%', 8));
    END LOOP;
    CLOSE cur;
  EXCEPTION WHEN OTHERS THEN refused('Dashboard');
  END;

  PROCEDURE officer_absentees(p_officer VARCHAR2) IS
    u sec_pkg.t_user;
    n NUMBER := 0;
  BEGIN
    u := sec_pkg.require_role(user_id_of(p_officer), 'AREA_OFFICER,ADMIN', 'VIEW_ABSENTEES');
    head('Residents still missing after 3+ sessions in a row');
    FOR r IN (SELECT m.* FROM v_missed_streak m JOIN v_village_geo g ON g.village = m.village
                AND g.cell = m.cell AND g.sector = m.sector AND g.district = m.district
               WHERE m.still_missing = 'Y' AND m.is_active = 'Y'
                 AND (u.role = 'ADMIN' OR g.district_id = u.district_id OR g.sector_id = u.sector_id)
               ORDER BY m.missed_in_row DESC, m.full_name FETCH FIRST 40 ROWS ONLY) LOOP
      n := n + 1;
      say(RPAD(r.full_name, 30) || RPAD(r.village || ', ' || r.sector, 36) || LPAD(r.missed_in_row, 3) || ' missed since '
          || TO_CHAR(r.first_missed, 'YYYY-MM-DD'));
    END LOOP;
    say(n || ' shown (up to 40).');
  EXCEPTION WHEN OTHERS THEN refused('Absentees');
  END;

  PROCEDURE officer_forecast(p_officer VARCHAR2) IS
    u sec_pkg.t_user;
    n NUMBER;
  BEGIN
    u := sec_pkg.require_role(user_id_of(p_officer), 'AREA_OFFICER,ADMIN', 'VIEW_FORECAST');
    n := forecast_pkg.refresh(u.user_id);
    IF NOT g_dry_run THEN COMMIT; END IF;
    head('Expected attendance next month');
    say(RPAD('District', 14) || LPAD('Linear', 8) || LPAD('MA3', 8) || LPAD('Err L', 8) || LPAD('Err M', 8)
        || '  Used    ' || LPAD('Forecast', 9) || LPAD('People', 8) || '  ');
    FOR r IN (SELECT f.* FROM v_forecast f JOIN district d ON d.name = f.district
               WHERE u.role = 'ADMIN' OR d.district_id = u.district_id
                  OR d.district_id = (SELECT district_id FROM sector WHERE sector_id = u.sector_id)
               ORDER BY f.forecast_pct) LOOP
      say(RPAD(r.district, 14) || LPAD(r.linear_pct || '%', 8) || LPAD(r.ma3_pct || '%', 8)
          || LPAD(NVL(TO_CHAR(r.linear_mae_pts), '-'), 8) || LPAD(NVL(TO_CHAR(r.ma3_mae_pts), '-'), 8)
          || '  ' || RPAD(r.chosen_method, 8) || LPAD(r.forecast_pct || '%', 9) || LPAD(r.expected_attendees, 8)
          || CASE WHEN r.warning = 'LOW' THEN '  LOW' END);
    END LOOP;
    say('Err = mean absolute error of each method when it predicted past months (percentage points).');
    say(n || ' district(s) flagged below ' || ROUND(100 * forecast_pkg.c_warn_below) || '%.');
  EXCEPTION WHEN OTHERS THEN refused('Forecast');
  END;

  ---------------------------------------------------------------- resident
  PROCEDURE resident_my_card(p_resident VARCHAR2) IS
    v VARCHAR2(64);
  BEGIN
    v := portal_pkg.my_qr(user_id_of(p_resident));
    say('Your QR code text: ' || v);
  EXCEPTION WHEN OTHERS THEN refused('My card');
  END;

  PROCEDURE resident_my_attendance(p_resident VARCHAR2) IS
    cur SYS_REFCURSOR;
    v_sid NUMBER; v_date DATE; v_status VARCHAR2(10); v_att CHAR(1); v_at TIMESTAMP WITH TIME ZONE;
    n NUMBER := 0; came NUMBER := 0;
  BEGIN
    cur := portal_pkg.my_attendance(user_id_of(p_resident));
    head('Your Umuganda attendance');
    LOOP
      FETCH cur INTO v_sid, v_date, v_status, v_att, v_at;
      EXIT WHEN cur%NOTFOUND;
      n := n + 1;
      IF v_att = 'Y' THEN came := came + 1; END IF;
      say(TO_CHAR(v_date, 'YYYY-MM-DD') || '  ' || CASE v_att WHEN 'Y' THEN 'present  ' || TO_CHAR(v_at, 'HH24:MI') ELSE 'absent' END);
    END LOOP;
    CLOSE cur;
    say('Present at ' || came || ' of ' || n || ' sessions.');
  EXCEPTION WHEN OTHERS THEN refused('My attendance');
  END;

  PROCEDURE resident_my_sessions(p_resident VARCHAR2) IS
    cur SYS_REFCURSOR;
    v_sid NUMBER; v_date DATE; v_status VARCHAR2(10);
    n NUMBER := 0;
  BEGIN
    cur := portal_pkg.my_upcoming_sessions(user_id_of(p_resident));
    head('Upcoming sessions in your village');
    LOOP
      FETCH cur INTO v_sid, v_date, v_status;
      EXIT WHEN cur%NOTFOUND;
      n := n + 1;
      say(TO_CHAR(v_date, 'Dy DD Mon YYYY') || '  ' || LOWER(v_status));
    END LOOP;
    CLOSE cur;
    IF n = 0 THEN say('None planned yet.'); END IF;
  EXCEPTION WHEN OTHERS THEN refused('My sessions');
  END;

  -------------------------------------------------------------- everyone
  PROCEDURE my_alerts(p_username VARCHAR2) IS
    u app_user%ROWTYPE;
    x sec_pkg.t_user;
    n NUMBER := 0;
  BEGIN
    u := user_row(p_username);
    x := sec_pkg.require_role(u.user_id, 'VILLAGE_LEADER,AREA_OFFICER,ADMIN', 'VIEW_ALERTS');
    head('Open alerts');
    FOR a IN (SELECT al.* FROM alert al LEFT JOIN v_village_geo g ON g.village_id = al.village_id
               WHERE al.status = 'OPEN'
                 AND (u.role = 'ADMIN'
                      OR (u.role = 'VILLAGE_LEADER' AND al.village_id = u.village_id)
                      OR (u.role = 'AREA_OFFICER' AND (al.district_id = u.district_id OR g.sector_id = u.sector_id)))
               ORDER BY al.created_at DESC FETCH FIRST 25 ROWS ONLY) LOOP
      n := n + 1;
      say(TO_CHAR(a.created_at, 'YYYY-MM-DD') || '  ' || RPAD(a.kind, 18) || a.message);
    END LOOP;
    say(n || ' shown (at most the newest 25).');
  EXCEPTION WHEN OTHERS THEN refused('Alerts');
  END;

  -- An administrator sees the country by district, a district officer their
  -- district by sector, a sector officer their sector by village. Every query
  -- carries the same two-part area filter (both NULL for an administrator).
  PROCEDURE answers(p_username VARCHAR2) IS
    u          sec_pkg.t_user;
    v_district district.name%TYPE;
    v_sector   sector.name%TYPE;
    v_level    VARCHAR2(10) := 'DISTRICT';
  BEGIN
    u := sec_pkg.require_role(user_id_of(p_username), 'AREA_OFFICER,ADMIN', 'VIEW_ANSWERS');
    IF u.sector_id IS NOT NULL THEN
      SELECT d.name, s.name INTO v_district, v_sector
        FROM sector s JOIN district d ON d.district_id = s.district_id WHERE s.sector_id = u.sector_id;
      v_level := 'VILLAGE';
      say('Your area: ' || v_sector || ' sector, ' || v_district || ' district');
    ELSIF u.district_id IS NOT NULL THEN
      SELECT name INTO v_district FROM district WHERE district_id = u.district_id;
      v_level := 'SECTOR';
      say('Your area: ' || v_district || ' district');
    END IF;

    head('Q1  Monthly attendance rate by ' || LOWER(v_level) || ' (last 3 months)');
    FOR r IN (SELECT area, month, rate_pct
                FROM (SELECT CASE v_level WHEN 'DISTRICT' THEN district WHEN 'SECTOR' THEN sector ELSE village END area,
                             month, rate_pct, MAX(month) OVER () last_month
                        FROM v_attendance_rate
                       WHERE area_level = v_level
                         AND (v_district IS NULL OR district = v_district)
                         AND (v_sector IS NULL OR sector = v_sector))
               WHERE month >= ADD_MONTHS(last_month, -2)
               ORDER BY area, month) LOOP
      say(RPAD(r.area, 14) || ' ' || TO_CHAR(r.month, 'YYYY-MM') || LPAD(r.rate_pct || '%', 8));
    END LOOP;

    head('Q2  Residents with 3+ missed sessions in a row');
    FOR r IN (SELECT area, COUNT(DISTINCT resident_id) people, 
                     COUNT(CASE WHEN still_missing = 'Y' AND is_active = 'Y' THEN 1 END) still
                FROM (SELECT CASE v_level WHEN 'DISTRICT' THEN district WHEN 'SECTOR' THEN sector ELSE village END area,
                             resident_id, still_missing, is_active
                        FROM v_missed_streak
                       WHERE (v_district IS NULL OR district = v_district)
                         AND (v_sector IS NULL OR sector = v_sector))
               GROUP BY area ORDER BY people DESC, area FETCH FIRST 10 ROWS ONLY) LOOP
      say(RPAD(r.area, 14) || LPAD(r.people, 5) || ' residents, ' || r.still || ' still missing');
    END LOOP;

    head('Q3  Planned tasks completed (all months)');
    FOR r IN (SELECT area, COUNT(*) p, COUNT(CASE WHEN status = 'COMPLETED' THEN 1 END) c
                FROM (SELECT CASE v_level WHEN 'DISTRICT' THEN g.district WHEN 'SECTOR' THEN g.sector ELSE g.village END area,
                             t.status
                        FROM session_task t
                        JOIN umuganda_session s ON s.session_id = t.session_id AND s.status = 'CLOSED'
                        JOIN v_village_geo g ON g.village_id = s.village_id
                       WHERE (v_district IS NULL OR g.district = v_district)
                         AND (v_sector IS NULL OR g.sector = v_sector))
               GROUP BY area ORDER BY c / p, area FETCH FIRST 10 ROWS ONLY) LOOP
      say(RPAD(r.area, 14) || LPAD(r.c, 5) || ' of ' || RPAD(r.p, 5) || LPAD(ROUND(100 * r.c / r.p, 1) || '%', 8));
    END LOOP;

    head('Q4  Materials used most, and the worst shortages');
    FOR r IN (SELECT m.name material, m.unit, COUNT(*) sessions_using, SUM(sm.qty_used) total_used
                FROM session_material sm
                JOIN material m ON m.material_id = sm.material_id
                JOIN umuganda_session s ON s.session_id = sm.session_id
                JOIN v_village_geo g ON g.village_id = s.village_id
               WHERE sm.qty_used > 0
                 AND (v_district IS NULL OR g.district = v_district)
                 AND (v_sector IS NULL OR g.sector = v_sector)
               GROUP BY m.name, m.unit ORDER BY sessions_using DESC, m.name FETCH FIRST 5 ROWS ONLY) LOOP
      say(RPAD(r.material, 16) || LPAD(r.sessions_using, 6) || ' sessions' || LPAD(r.total_used, 9) || ' ' || r.unit);
    END LOOP;
    FOR r IN (SELECT area, material, SUM(sessions_short) n, SUM(shortfall) s
                FROM (SELECT CASE v_level WHEN 'DISTRICT' THEN district ELSE sector END area,
                             material, sessions_short, shortfall
                        FROM v_material_shortage
                       WHERE (v_district IS NULL OR district = v_district)
                         AND (v_sector IS NULL OR sector = v_sector))
               GROUP BY area, material ORDER BY n DESC, s DESC, area, material FETCH FIRST 5 ROWS ONLY) LOOP
      say('  short: ' || RPAD(r.area, 14) || RPAD(r.material, 16) || r.n || ' sessions, ' || r.s || ' missing');
    END LOOP;

    head('Q5  Challenges reported most often, and where');
    FOR r IN (SELECT * FROM (
                SELECT challenge, district || ' / ' || sector top_place, reports,
                       SUM(reports) OVER (PARTITION BY challenge) total,
                       COUNT(*) OVER (PARTITION BY challenge, reports) - 1 ties,
                       ROW_NUMBER() OVER (PARTITION BY challenge ORDER BY reports DESC, district, sector) rn
                  FROM v_challenge_hotspots
                 WHERE (v_district IS NULL OR district = v_district)
                   AND (v_sector IS NULL OR sector = v_sector))
               WHERE rn = 1 ORDER BY total DESC, challenge) LOOP
      say(RPAD(r.challenge, 26) || LPAD(r.total, 6) || '  most in ' || r.top_place || ' (' || r.reports || ')'
          || CASE WHEN r.ties > 0 THEN ', tied with ' || r.ties || ' other sector(s)' END);
    END LOOP;

    head('Q6  Expected attendance next month');
    IF v_district IS NULL THEN
      say('Run app.officer_forecast(''' || p_username || ''') for the full table; the lowest five:');
    ELSE
      say('Forecasts are made per district:');
    END IF;
    FOR r IN (SELECT * FROM v_forecast WHERE v_district IS NULL OR district = v_district
               ORDER BY forecast_pct, district FETCH FIRST 5 ROWS ONLY) LOOP
      say(RPAD(r.district, 14) || LPAD(r.forecast_pct || '%', 8) || ' (' || r.chosen_method || '), about '
          || r.expected_attendees || ' of ' || r.active_residents || ' residents');
    END LOOP;
  EXCEPTION WHEN OTHERS THEN refused('Answers');
  END;
END app;
/
