-- Tests: each builds a fixture on real villages inside a savepoint, checks every invariant, then rolls back.
CREATE OR REPLACE PACKAGE test_pkg AS
  -- Runs every test (or those whose name contains p_filter). Returns failures.
  FUNCTION run_all(p_filter VARCHAR2 DEFAULT NULL, p_walk_steps PLS_INTEGER DEFAULT 400,
                   p_seed PLS_INTEGER DEFAULT 7) RETURN NUMBER;
END test_pkg;
/

CREATE OR REPLACE PACKAGE BODY test_pkg AS
  e_no_error EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_no_error, -20096);

  g_checks PLS_INTEGER;
  g_held   DBMS_OUTPUT.CHARARR;  -- output set aside while a console test runs
  g_nheld  INTEGER;

  TYPE t_fix IS RECORD (
    admin_id   NUMBER,
    v1 NUMBER, v2 NUMBER, v3 NUMBER,          -- v1, v2 same sector; v3 another district
    leader1 NUMBER, leader2 NUMBER, leader3 NUMBER,
    officer_s1 NUMBER,                        -- sector officer over v1, v2
    officer_d3 NUMBER,                        -- district officer over v3
    res_a NUMBER, res_b NUMBER, res_c NUMBER, res_v2 NUMBER,
    tok_a VARCHAR2(64), tok_b VARCHAR2(64), tok_c VARCHAR2(64), tok_v2 VARCHAR2(64),
    user_a NUMBER,                            -- RESIDENT account linked to res_a
    sector1 NUMBER,
    mat NUMBER,                               -- a material id                           -- sector of v1 and v2
    day DATE                                  -- a session day, a Saturday
  );
  f t_fix;
  g_nid NUMBER := 0;

  ------------------------------------------------------------------ helpers
  PROCEDURE ok(p_cond BOOLEAN, p_what VARCHAR2) IS
  BEGIN
    g_checks := g_checks + 1;
    IF p_cond IS NULL OR NOT p_cond THEN
      raise_application_error(-20095, 'check failed: ' || p_what);
    END IF;
  END;

  PROCEDURE eq(p_expected NUMBER, p_actual NUMBER, p_what VARCHAR2) IS
  BEGIN
    ok(p_expected = p_actual, p_what || ' (expected ' || p_expected || ', got ' || NVL(TO_CHAR(p_actual), 'null') || ')');
  END;

  -- Use in a handler after the call that must fail:  EXCEPTION WHEN OTHERS THEN refused(-20015, 'x');
  PROCEDURE refused(p_expected PLS_INTEGER, p_what VARCHAR2) IS
    v_code PLS_INTEGER := SQLCODE;
    v_msg  VARCHAR2(600) := SQLERRM;
  BEGIN
    g_checks := g_checks + 1;
    IF v_code = -20096 THEN
      raise_application_error(-20095, p_what || ': was accepted but must be refused with ' || p_expected);
    ELSIF v_code <> p_expected THEN
      raise_application_error(-20095, p_what || ': expected ' || p_expected || ' but got ' || v_msg);
    END IF;
  END;

  PROCEDURE should_have_failed IS
  BEGIN
    RAISE e_no_error;
  END;

  PROCEDURE at_day(p_day DATE, p_hours NUMBER DEFAULT 9) IS
  BEGIN
    clock_pkg.set_fixed(FROM_TZ(CAST(p_day AS TIMESTAMP) + NUMTODSINTERVAL(p_hours, 'HOUR'), 'Africa/Kigali'));
  END;

  FUNCTION nid(p_birth DATE, p_gender VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    g_nid := g_nid + 1;
    RETURN '1' || TO_CHAR(p_birth, 'YYYY') || CASE p_gender WHEN 'M' THEN '8' ELSE '7' END
           || '9' || LPAD(g_nid, 6, '0') || '000';
  END;

  FUNCTION person(p_actor NUMBER, p_village NUMBER, p_name VARCHAR2) RETURN NUMBER IS
    v_birth DATE := DATE '1990-05-17';
  BEGIN
    RETURN identity_pkg.register_resident(p_actor, nid(v_birth, 'F'), p_name, 'F', v_birth, p_village);
  END;

  -- Real villages that the generator has not used, so tests never collide with it.
  PROCEDURE build_fixture IS
    v_sector NUMBER;
    v_district NUMBER;
  BEGIN
    SELECT MIN(user_id) INTO f.admin_id FROM app_user WHERE role = 'ADMIN' AND is_active = 'Y';
    SELECT NVL(MAX(TO_NUMBER(SUBSTR(national_id, 8, 6))), 0) INTO g_nid FROM resident WHERE SUBSTR(national_id, 7, 1) = '9';
    -- Villages nobody uses yet (no accounts, residents or sessions), so the
    -- tests work the same before and after the generator has run.
    SELECT sector_id, district_id INTO v_sector, v_district FROM (
      SELECT g.sector_id, g.district_id FROM v_village_geo g
       WHERE NOT EXISTS (SELECT 1 FROM app_user u WHERE u.village_id = g.village_id)
         AND NOT EXISTS (SELECT 1 FROM resident r WHERE r.village_id = g.village_id)
         AND NOT EXISTS (SELECT 1 FROM umuganda_session s WHERE s.village_id = g.village_id)
       GROUP BY g.sector_id, g.district_id HAVING COUNT(*) >= 2
       ORDER BY g.sector_id FETCH FIRST 1 ROWS ONLY);
    f.sector1 := v_sector;
    SELECT MIN(village_id), MAX(village_id) INTO f.v1, f.v2 FROM (
      SELECT g.village_id FROM v_village_geo g
       WHERE g.sector_id = v_sector
         AND NOT EXISTS (SELECT 1 FROM app_user u WHERE u.village_id = g.village_id)
         AND NOT EXISTS (SELECT 1 FROM resident r WHERE r.village_id = g.village_id)
         AND NOT EXISTS (SELECT 1 FROM umuganda_session s WHERE s.village_id = g.village_id)
       ORDER BY g.village_id FETCH FIRST 2 ROWS ONLY);
    SELECT MIN(g.village_id) INTO f.v3 FROM v_village_geo g
     WHERE g.district_id <> v_district
       AND NOT EXISTS (SELECT 1 FROM app_user u WHERE u.village_id = g.village_id)
       AND NOT EXISTS (SELECT 1 FROM resident r WHERE r.village_id = g.village_id);

    -- Reference data the tests need, created if the generator has not run.
    SELECT MIN(material_id) INTO f.mat FROM material;
    IF f.mat IS NULL THEN
      f.mat := ref_pkg.add_material(f.admin_id, 'Hoe', 'piece');
    END IF;
    FOR c IN (SELECT 'HEAVY_RAIN' code, 'Heavy rain' label FROM dual UNION ALL SELECT 'INJURY', 'Minor injury on site' FROM dual) LOOP
      MERGE INTO challenge_type t USING (SELECT c.code code, c.label label FROM dual) x ON (t.code = x.code)
       WHEN NOT MATCHED THEN INSERT (code, label) VALUES (x.code, x.label);
    END LOOP;

    -- Next month's Umuganda day, registration a month before.
    f.day := gen_pkg.umuganda_day(ADD_MONTHS(clock_pkg.today, 1));
    clock_pkg.reset;
    at_day(f.day - 30);

    f.leader1 := identity_pkg.create_user(f.admin_id, 't.leader1', 'Test Leader One', 'VILLAGE_LEADER', p_village_id => f.v1);
    f.leader2 := identity_pkg.create_user(f.admin_id, 't.leader2', 'Test Leader Two', 'VILLAGE_LEADER', p_village_id => f.v2);
    f.leader3 := identity_pkg.create_user(f.admin_id, 't.leader3', 'Test Leader Three', 'VILLAGE_LEADER', p_village_id => f.v3);
    f.officer_s1 := identity_pkg.create_user(f.admin_id, 't.officer.s', 'Test Sector Officer', 'AREA_OFFICER', p_sector_id => v_sector);
    SELECT district_id INTO v_district FROM v_village_geo WHERE village_id = f.v3;
    f.officer_d3 := identity_pkg.create_user(f.admin_id, 't.officer.d', 'Test District Officer', 'AREA_OFFICER', p_district_id => v_district);

    f.res_a := person(f.leader1, f.v1, 'Uwase Aline');
    f.res_b := person(f.leader1, f.v1, 'Mugisha Eric');
    f.res_c := person(f.leader1, f.v1, 'Ingabire Grace');
    f.res_v2 := person(f.leader2, f.v2, 'Habimana Jean');
    f.tok_a := identity_pkg.issue_qr(f.leader1, f.res_a);
    f.tok_b := identity_pkg.issue_qr(f.leader1, f.res_b);
    f.tok_c := identity_pkg.issue_qr(f.leader1, f.res_c);
    f.tok_v2 := identity_pkg.issue_qr(f.leader2, f.res_v2);
    f.user_a := identity_pkg.create_user(f.admin_id, 't.res.a', 'Uwase Aline', 'RESIDENT', p_village_id => f.v1);
    identity_pkg.link_account(f.admin_id, f.res_a, f.user_a);
  END;


  -- A session in v1 on f.day: planned a week early with one task, opened,
  -- A and B scanned, task done, one material recorded, closed. Ready to report.
  FUNCTION full_session RETURN NUMBER IS
    s NUMBER;
    t NUMBER;
    x NUMBER;
  BEGIN
    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader1, f.v1, f.day);
    t := session_pkg.add_task(f.leader1, s, 'CLEANING', 'Clean the market');
    at_day(f.day, 8);
    session_pkg.open_session(f.leader1, s);
    x := session_pkg.scan_qr(f.leader1, s, f.tok_a);
    x := session_pkg.scan_qr(f.leader1, s, f.tok_b);
    session_pkg.set_task_status(f.leader1, t, 'COMPLETED');
    session_pkg.record_material(f.leader1, s, f.mat, 10, 8, 6);
    at_day(f.day, 11);
    session_pkg.close_session(f.leader1, s);
    RETURN s;
  END;

  -- Sum of row hashes over everything the APIs can change: equal before and
  -- after a refused call means the refusal left no trace.
  FUNCTION fingerprint RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT (SELECT NVL(SUM(ORA_HASH(session_id || ',' || resident_id || ',' || qr_id || ',' || scanned_at)), 0) FROM attendance)
         + (SELECT NVL(SUM(ORA_HASH(session_id || status || opened_at || closed_at)), 0) FROM umuganda_session)
         + (SELECT NVL(SUM(ORA_HASH(task_id || status || description)), 0) FROM session_task)
         + (SELECT NVL(SUM(ORA_HASH(session_id || ',' || material_id || ',' || qty_requested || ',' || qty_allocated || ',' || qty_used)), 0) FROM session_material)
         + (SELECT NVL(SUM(ORA_HASH(challenge_id || challenge_code)), 0) FROM session_challenge)
         + (SELECT NVL(SUM(ORA_HASH(session_id || status || reviewed_by || submitted_at)), 0) FROM session_report)
         + (SELECT NVL(SUM(ORA_HASH(qr_id || status || token)), 0) FROM qr_code)
         + (SELECT NVL(SUM(ORA_HASH(resident_id || is_active || user_id)), 0) FROM resident)
         + (SELECT NVL(SUM(ORA_HASH(user_id || role || is_active || village_id || sector_id || district_id)), 0) FROM app_user)
      INTO v FROM dual;
    RETURN v;
  END;

  --------------------------------------------------------------- rule tests
  PROCEDURE t_rule1_scan_once IS
    s NUMBER; x NUMBER; n NUMBER;
  BEGIN
    s := full_session;
    SELECT COUNT(*) INTO n FROM attendance WHERE session_id = s AND resident_id = f.res_a;
    eq(1, n, 'A recorded once');
    -- Reopen-free path: a second scan in a new open session for the same day is impossible,
    -- so test the duplicate on an open session in v2.
    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader2, f.v2, f.day);
    at_day(f.day, 8);
    session_pkg.open_session(f.leader2, s);
    x := session_pkg.scan_qr(f.leader2, s, f.tok_v2);
    BEGIN x := session_pkg.scan_qr(f.leader2, s, f.tok_v2); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_already_scanned, 'second scan'); END;
    -- Even a fresh card for the same person cannot be scanned twice.
    f.tok_v2 := identity_pkg.issue_qr(f.leader2, f.res_v2);
    BEGIN x := session_pkg.scan_qr(f.leader2, s, f.tok_v2); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_already_scanned, 'scan with a reissued card'); END;
    SELECT COUNT(*) INTO n FROM attendance WHERE session_id = s;
    eq(1, n, 'still one row');
  END;

  PROCEDURE t_rule2_only_village_leader IS
    s NUMBER; x NUMBER;
  BEGIN
    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader1, f.v1, f.day);
    BEGIN x := session_pkg.plan_session(f.leader2, f.v1, f.day + 7); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_out_of_scope, 'leader plans in another village'); END;
    at_day(f.day, 8);
    BEGIN session_pkg.open_session(f.leader2, s); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_out_of_scope, 'other leader opens'); END;
    session_pkg.open_session(f.leader1, s);
    BEGIN x := session_pkg.scan_qr(f.leader2, s, f.tok_a); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_out_of_scope, 'other leader scans'); END;
    BEGIN x := session_pkg.scan_qr(f.officer_s1, s, f.tok_a); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'officer scans'); END;
    BEGIN x := session_pkg.scan_qr(f.admin_id, s, f.tok_a); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'admin scans'); END;
    BEGIN x := session_pkg.scan_qr(f.user_a, s, f.tok_a); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'resident scans self'); END;
    BEGIN x := session_pkg.add_task(f.leader3, s, 'CLEANING', 'x'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_out_of_scope, 'other leader adds task'); END;
    BEGIN session_pkg.record_material(f.leader2, s, f.mat, 1, 1, 1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_out_of_scope, 'other leader records material'); END;
    BEGIN x := session_pkg.add_challenge(f.officer_s1, s, 'HEAVY_RAIN'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'officer adds challenge'); END;
    x := session_pkg.scan_qr(f.leader1, s, f.tok_a);
    eq(f.res_a, x, 'own leader scans');
  END;

  PROCEDURE t_rule3_open_on_date_only IS
    s NUMBER; x NUMBER;
  BEGIN
    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader1, f.v1, f.day);
    BEGIN x := session_pkg.plan_session(f.leader1, f.v1, f.day - 8); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_wrong_date, 'plan in the past'); END;
    BEGIN x := session_pkg.plan_session(f.leader1, f.v1, f.day); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_session_exists, 'second session same day'); END;
    BEGIN x := session_pkg.scan_qr(f.leader1, s, f.tok_a); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_session_not_open, 'scan before opening'); END;
    at_day(f.day - 1, 8);
    BEGIN session_pkg.open_session(f.leader1, s); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_wrong_date, 'open the day before'); END;
    at_day(f.day, 7);
    session_pkg.open_session(f.leader1, s);
    x := session_pkg.scan_qr(f.leader1, s, f.tok_a);
    -- Left open past midnight: still refused the next day.
    at_day(f.day + 1, 0.5);
    BEGIN x := session_pkg.scan_qr(f.leader1, s, f.tok_b); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_wrong_date, 'scan the next day'); END;
    -- Kigali time decides the date: 23:30 Kigali is 21:30 UTC, still the same day.
    clock_pkg.set_fixed(FROM_TZ(CAST(f.day AS TIMESTAMP) + NUMTODSINTERVAL(21.5, 'HOUR'), 'UTC'));
    x := session_pkg.scan_qr(f.leader1, s, f.tok_b);
    session_pkg.close_session(f.leader1, s);
    BEGIN x := session_pkg.scan_qr(f.leader1, s, f.tok_c); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_session_not_open, 'scan after closing'); END;
    BEGIN session_pkg.open_session(f.leader1, s); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_session_not_open, 'reopen a closed session'); END;
  END;

  PROCEDURE t_rule4_bad_codes_and_accounts IS
    s NUMBER; x NUMBER; v_old VARCHAR2(64); v_short NUMBER; v_dtok VARCHAR2(64); d NUMBER; v_edge VARCHAR2(64);
  BEGIN
    -- A card whose expiry date is the session day itself.
    UPDATE app_setting SET value = '30' WHERE name = 'QR_VALID_DAYS';
    v_edge := identity_pkg.issue_qr(f.leader1, person(f.leader1, f.v1, 'Uwera Solange'));
    -- A card valid for 10 days, issued now (30 days before the session).
    UPDATE app_setting SET value = '10' WHERE name = 'QR_VALID_DAYS';
    v_short := person(f.leader1, f.v1, 'Nshimiyimana Yves');
    v_dtok := identity_pkg.issue_qr(f.leader1, v_short);
    UPDATE app_setting SET value = '730' WHERE name = 'QR_VALID_DAYS';
    d := person(f.leader1, f.v1, 'Mukamana Diane');
    v_dtok := identity_pkg.issue_qr(f.leader1, d);

    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader1, f.v1, f.day);
    v_old := f.tok_b;
    f.tok_b := identity_pkg.issue_qr(f.leader1, f.res_b);
    identity_pkg.set_resident_active(f.leader1, f.res_c, FALSE);
    identity_pkg.set_user_active(f.admin_id, f.user_a, FALSE);
    at_day(f.day, 8);
    session_pkg.open_session(f.leader1, s);

    BEGIN x := session_pkg.scan_qr(f.leader1, s, 'UMG1-00000000000000000000000000000000'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_qr_invalid, 'unknown token'); END;
    BEGIN x := session_pkg.scan_qr(f.leader1, s, NULL); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_qr_invalid, 'empty token'); END;
    BEGIN x := session_pkg.scan_qr(f.leader1, s, ''' OR 1=1 --'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_qr_invalid, 'injection-shaped token'); END;
    BEGIN x := session_pkg.scan_qr(f.leader1, s, v_old); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_qr_revoked, 'replaced card'); END;
    SELECT token INTO v_old FROM qr_code WHERE resident_id = v_short;
    BEGIN x := session_pkg.scan_qr(f.leader1, s, v_old); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_qr_expired, 'expired card'); END;
    BEGIN x := session_pkg.scan_qr(f.leader1, s, v_edge); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_qr_expired, 'card on its expiry day'); END;
    BEGIN x := session_pkg.scan_qr(f.leader1, s, f.tok_c); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_resident_inactive, 'inactive resident'); END;
    BEGIN x := session_pkg.scan_qr(f.leader1, s, f.tok_a); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_resident_inactive, 'resident whose account is inactive'); END;
    BEGIN x := session_pkg.scan_qr(f.leader1, s, f.tok_v2); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_wrong_village, 'resident of another village'); END;
    x := session_pkg.scan_qr(f.leader1, s, f.tok_b);
    eq(f.res_b, x, 'current card accepted');
    x := session_pkg.scan_qr(f.leader1, s, '  ' || v_dtok || ' ');
    eq(d, x, 'surrounding spaces from the scanner are ignored');

    -- An inactive leader can do nothing at all.
    identity_pkg.set_user_active(f.admin_id, f.leader1, FALSE);
    BEGIN x := session_pkg.scan_qr(f.leader1, s, f.tok_b); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_inactive_user, 'inactive leader scans'); END;
    BEGIN session_pkg.close_session(f.leader1, s); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_inactive_user, 'inactive leader closes'); END;
    BEGIN x := identity_pkg.issue_qr(f.leader1, f.res_b); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_inactive_user, 'inactive leader issues a card'); END;
    BEGIN x := session_pkg.scan_qr(-1, s, f.tok_b); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_unknown_user, 'unknown account'); END;
  END;

  PROCEDURE t_rule5_materials IS
    s NUMBER; n NUMBER;
  BEGIN
    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader1, f.v1, f.day);
    session_pkg.record_material(f.leader1, s, f.mat, 10, 6, 6);
    BEGIN session_pkg.record_material(f.leader1, s, f.mat, 10, 6, 7); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_over_allocation, 'use more than allocated'); END;
    BEGIN session_pkg.record_material(f.leader1, s, f.mat, 10, -1, 0); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'negative allocation'); END;
    BEGIN session_pkg.record_material(f.leader1, s, -5, 1, 1, 1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'unknown material'); END;
    -- Lowering the allocation below what was used is the same violation.
    BEGIN session_pkg.record_material(f.leader1, s, f.mat, 10, 5, 6); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_over_allocation, 'allocation cut below use'); END;
    -- Bypassing the package does not help: the table refuses too.
    BEGIN UPDATE session_material SET qty_used = 99 WHERE session_id = s; should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(-2290, 'direct update past allocation'); END;
    SELECT qty_used INTO n FROM session_material WHERE session_id = s AND material_id = f.mat;
    eq(6, n, 'usage unchanged');
  END;

  PROCEDURE t_rule6_report_lifecycle IS
    s NUMBER; x NUMBER; t NUMBER; v_status VARCHAR2(20); n NUMBER;
  BEGIN
    -- Incomplete: no task, no material.
    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader1, f.v1, f.day);
    at_day(f.day, 8);
    session_pkg.open_session(f.leader1, s);
    BEGIN report_pkg.submit_report(f.leader1, s, 'too early'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_incomplete, 'submit while open'); END;
    x := session_pkg.scan_qr(f.leader1, s, f.tok_a);
    session_pkg.close_session(f.leader1, s);
    BEGIN report_pkg.submit_report(f.leader1, s, 'no task'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN
      refused(err_pkg.c_report_incomplete, 'submit without task and materials');
      ok(SQLERRM LIKE '%at least one task, materials%', 'message names what is missing: ' || SQLERRM);
    END;
    -- Tasks cannot be added once closed, so this session can never be reported: use a full one.
    BEGIN t := session_pkg.add_task(f.leader1, s, 'CLEANING', 'late'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_session_not_open, 'task after closing'); END;

    -- Complete in every other way, but still open.
    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader2, f.v2, f.day);
    t := session_pkg.add_task(f.leader2, s, 'CLEANING', 'Clean the market');
    at_day(f.day, 8);
    session_pkg.open_session(f.leader2, s);
    x := session_pkg.scan_qr(f.leader2, s, f.tok_v2);
    session_pkg.record_material(f.leader2, s, f.mat, 1, 1, 1);
    BEGIN report_pkg.submit_report(f.leader2, s, 'still open'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_incomplete, 'submit a complete session while open'); END;

    s := NULL;
    -- full_session uses v1 on f.day; move the incomplete one out of the way by testing v2's leader path instead.
    ROLLBACK TO SAVEPOINT test_start;
    build_fixture;
    s := full_session;
    BEGIN report_pkg.submit_report(f.leader2, s, 'x'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_out_of_scope, 'other leader submits'); END;
    BEGIN report_pkg.submit_report(f.officer_s1, s, 'x'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'officer submits'); END;
    report_pkg.submit_report(f.leader1, s, 'Two residents cleaned the market.');
    BEGIN report_pkg.submit_report(f.leader1, s, 'again'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_state, 'submit twice'); END;
    -- Under review: frozen.
    BEGIN x := session_pkg.add_challenge(f.leader1, s, 'HEAVY_RAIN'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_locked, 'challenge while under review'); END;
    -- Rejection reopens it for correction.
    BEGIN report_pkg.reject_report(f.officer_s1, s, NULL); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'reject without a reason'); END;
    BEGIN report_pkg.approve_report(f.officer_d3, s); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_out_of_scope, 'officer of another district approves'); END;
    BEGIN report_pkg.approve_report(f.leader1, s); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'leader approves own report'); END;
    report_pkg.reject_report(f.officer_s1, s, 'Add the rain problem.');
    at_day(f.day + 1);
    x := session_pkg.add_challenge(f.leader1, s, 'HEAVY_RAIN', 'Rain from 9am');
    report_pkg.submit_report(f.leader1, s, 'Two residents; rain from 9am.');
    report_pkg.approve_report(f.officer_s1, s, 'Thanks');
    SELECT status INTO v_status FROM session_report WHERE session_id = s;
    ok(v_status = 'APPROVED', 'approved');

    -- Approved: nothing changes, by package or by direct DML.
    BEGIN x := session_pkg.add_challenge(f.leader1, s, 'INJURY'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_locked, 'challenge after approval'); END;
    BEGIN session_pkg.record_material(f.leader1, s, f.mat, 10, 8, 1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_locked, 'material after approval'); END;
    SELECT MIN(task_id) INTO t FROM session_task WHERE session_id = s;
    BEGIN session_pkg.set_task_status(f.leader1, t, 'NOT_DONE'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_locked, 'task after approval'); END;
    BEGIN DELETE FROM attendance WHERE session_id = s; should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_locked, 'delete attendance after approval'); END;
    BEGIN UPDATE session_report SET summary = 'edited' WHERE session_id = s; should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_locked, 'edit approved report'); END;
    BEGIN DELETE FROM session_report WHERE session_id = s; should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_locked, 'delete approved report'); END;
    BEGIN DELETE FROM umuganda_session WHERE session_id = s; should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_locked, 'delete approved session'); END;
    BEGIN report_pkg.reject_report(f.officer_s1, s, 'changed my mind'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_report_state, 'reject after approval'); END;
    SELECT COUNT(*) INTO n FROM attendance WHERE session_id = s;
    eq(2, n, 'attendance intact');
  END;

  ------------------------------------------------------------- roles, scope
  PROCEDURE t_roles_and_privacy IS
    s NUMBER; x NUMBER; cur SYS_REFCURSOR; n NUMBER := 0; n_other NUMBER;
    v_sid NUMBER; v_date DATE; v_status VARCHAR2(10); v_att CHAR(1); v_at TIMESTAMP WITH TIME ZONE;
    r v_attendance_rate%ROWTYPE;
    v_d3 NUMBER;
  BEGIN
    SELECT district_id INTO v_d3 FROM v_village_geo WHERE village_id = f.v3;
    s := full_session;
    -- The resident sees their own card and their own record only.
    ok(portal_pkg.my_qr(f.user_a) = f.tok_a, 'my_qr returns own token');
    cur := portal_pkg.my_attendance(f.user_a);
    LOOP
      FETCH cur INTO v_sid, v_date, v_status, v_att, v_at;
      EXIT WHEN cur%NOTFOUND;
      n := n + 1;
      ok(v_sid = s AND v_att = 'Y', 'own attendance row');
    END LOOP;
    CLOSE cur;
    eq(1, n, 'one session in history');
    BEGIN x := identity_pkg.create_user(f.user_a, 'sneaky', 'x', 'ADMIN'); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'resident creates admin'); END;
    BEGIN x := identity_pkg.register_resident(f.user_a, nid(DATE '1990-01-01', 'M'), 'x', 'M', DATE '1990-01-01', f.v1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'resident registers someone'); END;
    BEGIN cur := dashboard_pkg.attendance(f.user_a); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'resident opens dashboard'); END;
    BEGIN x := portal_pkg.my_qr(f.officer_s1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_role_denied, 'officer has no portal'); END;
    -- Leader 2 cannot touch village 1 residents.
    BEGIN identity_pkg.set_resident_active(f.leader2, f.res_a, FALSE); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_out_of_scope, 'leader deactivates a resident elsewhere'); END;
    BEGIN x := identity_pkg.issue_qr(f.leader2, f.res_a); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_out_of_scope, 'leader issues card elsewhere'); END;
    -- Admin safety.
    BEGIN identity_pkg.set_user_active(f.admin_id, f.admin_id, FALSE); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'admin deactivates self'); END;
    BEGIN x := identity_pkg.create_user(f.admin_id, 't.leader1b', 'x', 'VILLAGE_LEADER', p_village_id => f.v1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'second active leader'); END;
    BEGIN x := identity_pkg.create_user(f.admin_id, 't.bad', 'x', 'AREA_OFFICER', p_village_id => f.v1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'officer scoped to a village'); END;

    -- Officers see only their own area on the dashboard.
    at_day(f.day, 12);
    session_pkg.open_session(f.leader2, session_pkg.plan_session(f.leader2, f.v2, f.day));
    cur := dashboard_pkg.attendance(f.officer_d3);
    n := 0;
    LOOP
      FETCH cur INTO r; EXIT WHEN cur%NOTFOUND;
      IF r.district_id IS NULL OR r.district_id <> v_d3 OR r.village_id = f.v1 THEN n := n + 1; END IF;
    END LOOP;
    CLOSE cur;
    eq(0, n, 'district officer of v3 sees only its own district, nothing of v1');
    cur := dashboard_pkg.attendance(f.officer_s1);
    n := 0; n_other := 0;
    LOOP
      FETCH cur INTO r; EXIT WHEN cur%NOTFOUND;
      n := n + 1;
      IF r.sector_id IS NULL OR r.sector_id <> f.sector1 THEN n_other := n_other + 1; END IF;
    END LOOP;
    CLOSE cur;
    ok(n >= 3, 'sector officer sees sector, cell and village rows (' || n || ')');
    eq(0, n_other, 'no rows outside the sector');
  END;

  PROCEDURE t_identity_cleanliness IS
    x NUMBER; v_nid VARCHAR2(16); v_name VARCHAR2(120);
  BEGIN
    SELECT national_id INTO v_nid FROM resident WHERE resident_id = f.res_a;
    BEGIN x := identity_pkg.register_resident(f.leader1, v_nid, 'Dup', 'F', DATE '1990-05-17', f.v1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'same national ID twice'); END;
    BEGIN x := identity_pkg.register_resident(f.leader1, '1199080000000000', 'Wrong year', 'M', DATE '1991-01-01', f.v1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'birth year disagrees with ID'); END;
    BEGIN x := identity_pkg.register_resident(f.leader1, '1199070000000000', 'Wrong gender', 'M', DATE '1990-01-01', f.v1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'gender disagrees with ID'); END;
    BEGIN x := identity_pkg.register_resident(f.leader1, '12345', 'Short', 'M', DATE '1990-01-01', f.v1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'short ID'); END;
    BEGIN x := identity_pkg.register_resident(f.leader1, nid(clock_pkg.today - 365 * 10, 'M'), 'Child', 'M', clock_pkg.today - 365 * 10, f.v1); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_bad_input, 'under 16'); END;
    x := identity_pkg.register_resident(f.leader1, nid(DATE '1985-02-02', 'M'), '   Kamanzi    Patrick  ', 'M', DATE '1985-02-02', f.v1);
    SELECT full_name INTO v_name FROM resident WHERE resident_id = x;
    ok(v_name = 'Kamanzi Patrick', 'name spaces cleaned');
  END;

  PROCEDURE t_audit_survives_rollback IS
    s NUMBER; x NUMBER; n0 NUMBER; n1 NUMBER;
  BEGIN
    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader1, f.v1, f.day);
    SELECT COUNT(*) INTO n0 FROM audit_log WHERE outcome = 'DENIED' AND action = 'SCAN_QR';
    BEGIN x := session_pkg.scan_qr(f.leader1, s, f.tok_a); should_have_failed;
    EXCEPTION WHEN OTHERS THEN refused(err_pkg.c_session_not_open, 'scan before open'); END;
    ROLLBACK TO SAVEPOINT test_start;
    SELECT COUNT(*) INTO n1 FROM audit_log WHERE outcome = 'DENIED' AND action = 'SCAN_QR';
    eq(n0 + 1, n1, 'refused scan is still in the audit log after rollback');
    build_fixture;
  END;

  -- Four sessions with a known pattern: A always comes, B misses three in a
  -- row, C misses two then comes back.
  PROCEDURE t_analytics_known_history IS
    s NUMBER; x NUMBER; t NUMBER; d DATE; n NUMBER; v_rate NUMBER;
    TYPE t_pat IS TABLE OF VARCHAR2(3);
    v_pat t_pat := t_pat('ABC', 'A', 'A', 'AC');
  BEGIN
    FOR i IN 1 .. 4 LOOP
      d := gen_pkg.umuganda_day(ADD_MONTHS(f.day, i - 1));
      at_day(d - 7);
      s := session_pkg.plan_session(f.leader1, f.v1, d);
      t := session_pkg.add_task(f.leader1, s, 'CLEANING', 'Clean');
      at_day(d, 8);
      session_pkg.open_session(f.leader1, s);
      IF INSTR(v_pat(i), 'A') > 0 THEN x := session_pkg.scan_qr(f.leader1, s, f.tok_a); END IF;
      IF INSTR(v_pat(i), 'B') > 0 THEN x := session_pkg.scan_qr(f.leader1, s, f.tok_b); END IF;
      IF INSTR(v_pat(i), 'C') > 0 THEN x := session_pkg.scan_qr(f.leader1, s, f.tok_c); END IF;
      session_pkg.set_task_status(f.leader1, t, CASE WHEN i = 2 THEN 'NOT_DONE' ELSE 'COMPLETED' END);
      session_pkg.record_material(f.leader1, s, f.mat, 10, CASE WHEN i = 1 THEN 4 ELSE 10 END, 3);
      session_pkg.close_session(f.leader1, s);
    END LOOP;

    SELECT COUNT(*) INTO n FROM v_missed_streak WHERE resident_id = f.res_b AND missed_in_row = 3 AND still_missing = 'Y';
    eq(1, n, 'B: one streak of three, still missing');
    SELECT COUNT(*) INTO n FROM v_missed_streak WHERE resident_id IN (f.res_a, f.res_c);
    eq(0, n, 'A and C have no streak');
    SELECT rate_pct INTO v_rate FROM v_attendance_rate
     WHERE area_level = 'VILLAGE' AND village_id = f.v1 AND month = TRUNC(f.day, 'MM');
    eq(100, v_rate, 'first month 3 of 3');
    SELECT rate_pct INTO v_rate FROM v_attendance_rate
     WHERE area_level = 'VILLAGE' AND village_id = f.v1 AND month = TRUNC(ADD_MONTHS(f.day, 1), 'MM');
    eq(33.3, v_rate, 'second month 1 of 3');
    -- Views against counts taken straight from the tables (generated data
    -- in the same district or sector is included on both sides).
    SELECT NVL(SUM(sessions_short), 0) INTO n FROM v_material_shortage
     WHERE sector = (SELECT name FROM sector WHERE sector_id = f.sector1)
       AND district = (SELECT district FROM v_village_geo WHERE village_id = f.v1);
    SELECT n - COUNT(*) INTO n FROM session_material sm JOIN umuganda_session s ON s.session_id = sm.session_id
      JOIN v_village_geo g ON g.village_id = s.village_id
     WHERE g.sector_id = f.sector1 AND sm.qty_requested > sm.qty_allocated;
    eq(0, n, 'shortage view matches the tables');
    SELECT COUNT(*) INTO n FROM session_material sm JOIN umuganda_session s ON s.session_id = sm.session_id
     WHERE s.village_id = f.v1 AND sm.qty_requested > sm.qty_allocated;
    eq(1, n, 'our village was short once');
    SELECT completed INTO n FROM v_task_completion
     WHERE district = (SELECT district FROM v_village_geo WHERE village_id = f.v1) AND month = TRUNC(ADD_MONTHS(f.day, 1), 'MM');
    SELECT n - COUNT(*) INTO n FROM session_task t JOIN umuganda_session s ON s.session_id = t.session_id
      JOIN v_village_geo g ON g.village_id = s.village_id
     WHERE g.district_id = (SELECT district_id FROM v_village_geo WHERE village_id = f.v1)
       AND TRUNC(s.session_date, 'MM') = TRUNC(ADD_MONTHS(f.day, 1), 'MM')
       AND s.status = 'CLOSED' AND t.status = 'COMPLETED';
    eq(0, n, 'task view matches the tables');
  END;

  PROCEDURE t_automation_and_history IS
    s NUMBER; x NUMBER; t NUMBER; d DATE; n NUMBER; v_exp DATE; v_iss DATE; v_who NUMBER;
  BEGIN
    -- Card expiry is filled by trigger from the setting.
    SELECT issued_on, expires_on INTO v_iss, v_exp FROM qr_code WHERE resident_id = f.res_a AND status = 'ACTIVE';
    eq(730, v_exp - v_iss, 'expiry computed from QR_VALID_DAYS');

    -- Four sessions; C never comes. Turnout 1/3, then 2/3.
    FOR i IN 1 .. 4 LOOP
      d := gen_pkg.umuganda_day(ADD_MONTHS(f.day, i - 1));
      at_day(d - 7);
      s := session_pkg.plan_session(f.leader1, f.v1, d);
      t := session_pkg.add_task(f.leader1, s, 'CLEANING', 'Clean');
      at_day(d, 8);
      session_pkg.open_session(f.leader1, s);
      x := session_pkg.scan_qr(f.leader1, s, f.tok_a);
      IF i > 1 THEN x := session_pkg.scan_qr(f.leader1, s, f.tok_b); END IF;
      SELECT attended_count INTO n FROM umuganda_session WHERE session_id = s;
      eq(CASE WHEN i > 1 THEN 2 ELSE 1 END, n, 'attended_count kept by trigger');
      session_pkg.record_material(f.leader1, s, f.mat, 10, CASE WHEN i = 1 THEN 4 ELSE 10 END, 3);
      session_pkg.set_task_status(f.leader1, t, 'COMPLETED');
      session_pkg.close_session(f.leader1, s);
      SELECT COUNT(*) INTO n FROM alert WHERE session_id = s AND kind = 'LOW_TURNOUT';
      eq(CASE WHEN i = 1 THEN 1 ELSE 0 END, n, 'low turnout alert only when under 60%');
      SELECT COUNT(*) INTO n FROM alert WHERE session_id = s AND kind = 'MATERIAL_SHORTAGE';
      eq(CASE WHEN i = 1 THEN 1 ELSE 0 END, n, 'shortage alert only when short');
      SELECT COUNT(*) INTO n FROM alert WHERE session_id = s AND kind = 'ABSENT_3_IN_A_ROW' AND resident_id = f.res_c;
      eq(CASE WHEN i = 3 THEN 1 ELSE 0 END, n, 'absence alert on the third miss, once');
      SELECT COUNT(*) INTO n FROM alert WHERE session_id = s AND kind = 'ABSENT_3_IN_A_ROW' AND resident_id <> f.res_c;
      eq(0, n, 'nobody else flagged');
    END LOOP;

    -- A removed scan takes the count down and leaves a history row.
    DELETE FROM attendance WHERE session_id = s AND resident_id = f.res_b;
    SELECT attended_count INTO n FROM umuganda_session WHERE session_id = s;
    eq(1, n, 'attended_count goes down when a scan is removed');
    SELECT COUNT(*) INTO n FROM change_history WHERE table_name = 'ATTENDANCE' AND operation = 'DELETE'
       AND changed_at >= clock_pkg.now - INTERVAL '1' DAY;
    ok(n >= 1, 'history keeps the removed scan');

    -- Rejection reaches the village; history records who decided.
    report_pkg.submit_report(f.leader1, s, 'x');
    report_pkg.reject_report(f.officer_s1, s, 'Count again');
    SELECT COUNT(*) INTO n FROM alert WHERE session_id = s AND kind = 'REPORT_REJECTED' AND village_id = f.v1;
    eq(1, n, 'rejection alert');
    SELECT MAX(actor_id) INTO v_who FROM change_history
     WHERE table_name = 'SESSION_REPORT' AND row_key = TO_CHAR(s) AND details LIKE '%SUBMITTED -> REJECTED%';
    eq(f.officer_s1, v_who, 'history names the officer who rejected');
    SELECT COUNT(*) INTO n FROM change_history
     WHERE table_name = 'SESSION_REPORT' AND row_key = TO_CHAR(s)
       AND details LIKE '%reviewed\_by: (empty) -> ' || f.officer_s1 || ';%' ESCAPE '\';
    eq(1, n, 'history keeps the reviewer as a changed value');
    SELECT COUNT(*) INTO n FROM change_history
     WHERE table_name = 'APP_USER' AND row_key = TO_CHAR(f.leader1) AND operation = 'INSERT' AND actor_id = f.admin_id;
    eq(1, n, 'history names the admin who created the leader');
  END;

  ---------------------------------------------------------------- console (app)
  -- The console prints as it works. hold_output sets the earlier test results
  -- aside; the runner calls release_output, which drops what the console
  -- printed meanwhile and puts those results back.
  PROCEDURE hold_output IS
  BEGIN
    g_nheld := 1000000;
    DBMS_OUTPUT.GET_LINES(g_held, g_nheld);
  END;

  -- What was printed since the last call.
  FUNCTION printed RETURN VARCHAR2 IS
    v_lines DBMS_OUTPUT.CHARARR;
    v_n     INTEGER := 1000000;
    v_out   VARCHAR2(32767);
  BEGIN
    DBMS_OUTPUT.GET_LINES(v_lines, v_n);
    FOR i IN 1 .. v_n LOOP v_out := v_out || v_lines(i) || CHR(10); END LOOP;
    RETURN v_out;
  END;

  PROCEDURE release_output IS
    v_dropped VARCHAR2(32767);
  BEGIN
    IF g_nheld IS NOT NULL THEN
      v_dropped := printed;
      FOR i IN 1 .. g_nheld LOOP DBMS_OUTPUT.PUT_LINE(g_held(i)); END LOOP;
      g_nheld := NULL;
    END IF;
  END;

  FUNCTION answers_text(p_username VARCHAR2) RETURN VARCHAR2 IS
    v_before VARCHAR2(32767) := printed;
  BEGIN
    app.answers(p_username);
    RETURN printed;
  END;

  PROCEDURE t_console_corrections IS
    s NUMBER; s_next NUMBER; x NUMBER; n NUMBER; v_mat material.name%TYPE; v_status VARCHAR2(20);
  BEGIN
    hold_output;
    app.set_dry_run(TRUE);
    SELECT name INTO v_mat FROM material WHERE material_id = f.mat;
    -- Left open past midnight: the leader can still close it the next day.
    at_day(f.day - 7);
    s := session_pkg.plan_session(f.leader1, f.v1, f.day);
    x := session_pkg.add_task(f.leader1, s, 'CLEANING', 'Clean the market');
    at_day(f.day, 8);
    session_pkg.open_session(f.leader1, s);
    x := session_pkg.scan_qr(f.leader1, s, f.tok_a);
    at_day(f.day + 1);
    app.leader_close_session('t.leader1');
    SELECT status INTO v_status FROM umuganda_session WHERE session_id = s;
    ok(v_status = 'CLOSED', 'session left open overnight is closed from the console');
    -- With no other session in sight, a late entry goes to the one just closed.
    app.leader_record_material('t.leader1', v_mat, 10, 8, 6);
    SELECT COUNT(*) INTO n FROM session_material WHERE session_id = s AND qty_used = 6;
    eq(1, n, 'material recorded the day after goes to that session');

    -- Report sent back after next month's session is already planned.
    app.leader_submit_report('t.leader1', s, 'One resident.');
    s_next := session_pkg.plan_session(f.leader1, f.v1, gen_pkg.umuganda_day(ADD_MONTHS(f.day, 1)));
    app.officer_reject('t.officer.s', s, 'Check the material.');
    app.leader_record_material('t.leader1', v_mat, 10, 8, 5);
    app.leader_add_challenge('t.leader1', 'HEAVY_RAIN');
    ok(printed LIKE '%p_session_id => ' || s || ' to correct%p_session_id => ' || s_next || ' for the next%',
       'the leader is asked which session, with both ids');
    SELECT COUNT(*) INTO n FROM session_material WHERE session_id = s_next;
    SELECT n + COUNT(*) INTO n FROM session_challenge WHERE session_id = s_next;
    eq(0, n, 'a correction never lands in next month''s session');
    SELECT qty_used INTO n FROM session_material WHERE session_id = s;
    eq(6, n, 'nothing changes until the leader says which session');
    app.leader_record_material('t.leader1', v_mat, 10, 8, 5, p_session_id => s);
    app.leader_add_challenge('t.leader1', 'HEAVY_RAIN', p_session_id => s);
    SELECT qty_used INTO n FROM session_material WHERE session_id = s;
    eq(5, n, 'rejected report corrected from the console');
    SELECT COUNT(*) INTO n FROM session_challenge WHERE session_id = s;
    eq(1, n, 'challenge added to the rejected session');
    app.leader_record_material('t.leader2', v_mat, 1, 1, 1, p_session_id => s);
    SELECT qty_used INTO n FROM session_material WHERE session_id = s;
    eq(5, n, 'naming a session does not get round the village check');
    app.leader_submit_report('t.leader1', s, 'Corrected.');
    app.officer_approve('t.officer.s', s);
    SELECT status INTO v_status FROM session_report WHERE session_id = s;
    ok(v_status = 'APPROVED', 'corrected report approved');
    -- The last session is settled now, so the next one is the only choice.
    app.leader_record_material('t.leader1', v_mat, 4, 4, 0);
    SELECT COUNT(*) INTO n FROM session_material WHERE session_id = s_next;
    eq(1, n, 'planning materials for the next session still works');
  END;

  -- An officer's answers depend only on their own area: work recorded in
  -- another district changes nothing they see, work in their own does.
  PROCEDURE t_answers_stay_in_area IS
    s NUMBER; v_other VARCHAR2(32767); v_own VARCHAR2(32767); v_admin VARCHAR2(60); v_country VARCHAR2(32767);
  BEGIN
    hold_output;
    app.set_dry_run(TRUE);
    SELECT username INTO v_admin FROM app_user WHERE user_id = f.admin_id;
    v_other := answers_text('t.officer.d');
    v_own := answers_text('t.officer.s');
    v_country := answers_text(v_admin);
    s := full_session;
    -- Quantities large enough to show in any top list that wrongly counts them.
    FOR m IN (SELECT material_id FROM material) LOOP
      session_pkg.record_material(f.leader1, s, m.material_id, 90000, 80000, 70000);
    END LOOP;
    s := session_pkg.add_challenge(f.leader1, s, 'HEAVY_RAIN');
    ok(answers_text('t.officer.d') = v_other, 'another district''s session changes nothing for this officer');
    ok(answers_text('t.officer.s') <> v_own, 'the officer over the village sees it');
    ok(answers_text(v_admin) <> v_country, 'the administrator sees it');
    ok(INSTR(answers_text('t.leader1'), 'Not allowed for your role') > 0, 'a leader has no area answers');
  END;

  ----------------------------------------------------- random walk (invariants)
  -- p_steps random calls by random actors with mostly-random arguments. After
  -- every call: a refusal must be an explained application error (-20001..-20099)
  -- and must leave no trace (same fingerprint); a success must keep every
  -- invariant true; and a scan must agree with a model of who was scanned.
  PROCEDURE t_random_walk(p_steps PLS_INTEGER, p_seed PLS_INTEGER) IS
    TYPE t_nums IS TABLE OF NUMBER;
    TYPE t_strs IS TABLE OF VARCHAR2(64);
    TYPE t_seen IS TABLE OF PLS_INTEGER INDEX BY VARCHAR2(40);
    TYPE t_tally IS TABLE OF PLS_INTEGER INDEX BY VARCHAR2(60);
    actors   t_nums;
    villages t_nums;
    sessions t_nums := t_nums();
    tasks    t_nums := t_nums();
    residents t_nums;
    tokens   t_strs;
    seen     t_seen;
    tally    t_tally;
    v_op     PLS_INTEGER;
    v_actor  NUMBER;
    v_sess   NUMBER;
    v_before NUMBER;
    v_x      NUMBER;
    v_tok    VARCHAR2(64);
    v_res    NUMBER;
    v_key    VARCHAR2(60);
    v_code   PLS_INTEGER;
    v_msg    VARCHAR2(600);
    v_days   t_nums;

    FUNCTION any_of(p t_nums) RETURN NUMBER IS
    BEGIN
      IF p.COUNT = 0 THEN RETURN -1; END IF;
      RETURN p(TRUNC(DBMS_RANDOM.VALUE(1, p.COUNT + 1)));
    END;
    FUNCTION r(n PLS_INTEGER) RETURN PLS_INTEGER IS BEGIN RETURN TRUNC(DBMS_RANDOM.VALUE(0, n)); END;
    PROCEDURE bump(k VARCHAR2) IS
    BEGIN
      tally(k) := CASE WHEN tally.EXISTS(k) THEN tally(k) + 1 ELSE 1 END;
    END;
  BEGIN
    DBMS_RANDOM.SEED(p_seed);
    actors := t_nums(f.admin_id, f.leader1, f.leader1, f.leader1, f.leader2, f.leader2, f.leader3,
                     f.officer_s1, f.officer_d3, f.user_a, -1);
    villages := t_nums(f.v1, f.v1, f.v2, f.v3);
    residents := t_nums(f.res_a, f.res_b, f.res_c, f.res_v2);
    tokens := t_strs(f.tok_a, f.tok_b, f.tok_c, f.tok_v2, 'UMG1-not-a-real-card', NULL);
    -- Clock positions around three consecutive Umuganda days.
    v_days := t_nums(-7, -1, 0, 0, 0, 1, 21, 28, 28, 35);

    FOR step IN 1 .. p_steps LOOP
      v_op := r(16);
      v_actor := any_of(actors);
      v_sess := CASE WHEN r(10) = 0 THEN -1 ELSE any_of(sessions) END;
      v_before := fingerprint;
      v_key := NULL;
      BEGIN
        CASE v_op
          WHEN 0 THEN  -- move the clock
            at_day(f.day + any_of(v_days), 7 + r(6));
          WHEN 1 THEN
            v_x := session_pkg.plan_session(v_actor, any_of(villages),
                     gen_pkg.umuganda_day(ADD_MONTHS(f.day, r(3))) - CASE WHEN r(5) = 0 THEN 3 ELSE 0 END);
            sessions.EXTEND; sessions(sessions.COUNT) := v_x;
          WHEN 2 THEN session_pkg.open_session(v_actor, v_sess);
          WHEN 3 THEN session_pkg.close_session(v_actor, v_sess);
          WHEN 4 THEN
            v_tok := tokens(TRUNC(DBMS_RANDOM.VALUE(1, tokens.COUNT + 1)));
            v_res := session_pkg.scan_qr(v_actor, v_sess, v_tok);
            v_key := v_sess || ':' || v_res;
            ok(NOT seen.EXISTS(v_key), 'model: ' || v_key || ' scanned twice');
            seen(v_key) := 1;
          WHEN 5 THEN
            v_x := session_pkg.add_task(v_actor, v_sess, CASE r(3) WHEN 0 THEN 'CLEANING' WHEN 1 THEN 'DRAINAGE' ELSE 'BOGUS' END, 'walk task');
            tasks.EXTEND; tasks(tasks.COUNT) := v_x;
          WHEN 6 THEN session_pkg.set_task_status(v_actor, any_of(tasks), CASE r(4) WHEN 0 THEN 'PLANNED' WHEN 1 THEN 'COMPLETED' WHEN 2 THEN 'NOT_DONE' ELSE 'MAYBE' END);
          WHEN 7 THEN session_pkg.record_material(v_actor, v_sess, f.mat, r(10), r(10), r(12) - 1);
          WHEN 8 THEN v_x := session_pkg.add_challenge(v_actor, v_sess, CASE r(3) WHEN 0 THEN 'HEAVY_RAIN' WHEN 1 THEN 'INJURY' ELSE 'NOPE' END);
          WHEN 9 THEN report_pkg.submit_report(v_actor, v_sess, 'walk');
          WHEN 10 THEN report_pkg.approve_report(v_actor, v_sess);
          WHEN 11 THEN report_pkg.reject_report(v_actor, v_sess, CASE WHEN r(3) > 0 THEN 'fix it' END);
          WHEN 12 THEN
            v_x := r(4) + 1;
            v_tok := identity_pkg.issue_qr(v_actor, residents(v_x));
            tokens.EXTEND; tokens(tokens.COUNT) := v_tok;   -- old cards stay in the pile
          WHEN 13 THEN identity_pkg.set_resident_active(v_actor, any_of(residents), r(3) > 0);
          WHEN 14 THEN identity_pkg.set_user_active(v_actor, any_of(actors), r(4) > 0);
          ELSE v_tok := portal_pkg.my_qr(v_actor);
        END CASE;
        bump('op' || LPAD(v_op, 2, '0') || ' ok');
        inv_pkg.assert_all('identity', 'step ' || step || ' op ' || v_op);
        inv_pkg.assert_all('sessions', 'step ' || step || ' op ' || v_op);
        inv_pkg.assert_all('reports', 'step ' || step || ' op ' || v_op);
        inv_pkg.assert_all('analytics', 'step ' || step || ' op ' || v_op);
        inv_pkg.assert_all('automation', 'step ' || step || ' op ' || v_op);
        inv_pkg.assert_all('history', 'step ' || step || ' op ' || v_op);
      EXCEPTION
        WHEN OTHERS THEN
          v_code := SQLCODE; v_msg := SQLERRM;
          IF v_code IN (-20095, -20099) THEN RAISE; END IF;     -- a check or invariant failed
          ok(v_code BETWEEN -20099 AND -20001,
             'step ' || step || ' op ' || v_op || ' refused without a clear message: ' || v_msg);
          ok(fingerprint = v_before, 'step ' || step || ' op ' || v_op || ' refused but changed data: ' || v_msg);
          IF v_op = 4 AND v_code = err_pkg.c_already_scanned THEN
            NULL;  -- model agrees only if the resident really was scanned: checked by ATTENDANCE PK
          END IF;
          bump('op' || LPAD(v_op, 2, '0') || ' refused ' || v_code);
      END;
    END LOOP;

    v_key := tally.FIRST;
    WHILE v_key IS NOT NULL LOOP
      DBMS_OUTPUT.PUT_LINE('      ' || RPAD(v_key, 28) || tally(v_key));
      v_key := tally.NEXT(v_key);
    END LOOP;
  END;

  ------------------------------------------------------------------- runner
  FUNCTION run_all(p_filter VARCHAR2 DEFAULT NULL, p_walk_steps PLS_INTEGER DEFAULT 400,
                   p_seed PLS_INTEGER DEFAULT 7) RETURN NUMBER IS
    TYPE t_list IS TABLE OF VARCHAR2(60);
    v_tests  t_list := t_list('t_rule1_scan_once', 't_rule2_only_village_leader', 't_rule3_open_on_date_only',
                              't_rule4_bad_codes_and_accounts', 't_rule5_materials', 't_rule6_report_lifecycle',
                              't_roles_and_privacy', 't_identity_cleanliness', 't_audit_survives_rollback',
                              't_analytics_known_history', 't_automation_and_history', 't_console_corrections',
                              't_answers_stay_in_area', 't_random_walk');
    v_run    NUMBER := inv_run_seq.NEXTVAL;
    v_failed NUMBER := 0;
    v_msg    VARCHAR2(1000);
  BEGIN
    FOR i IN 1 .. v_tests.COUNT LOOP
      CONTINUE WHEN p_filter IS NOT NULL AND INSTR(v_tests(i), p_filter) = 0;
      g_checks := 0;
      v_msg := NULL;
      SAVEPOINT test_start;
      BEGIN
        build_fixture;
        CASE v_tests(i)
          WHEN 't_rule1_scan_once' THEN t_rule1_scan_once;
          WHEN 't_rule2_only_village_leader' THEN t_rule2_only_village_leader;
          WHEN 't_rule3_open_on_date_only' THEN t_rule3_open_on_date_only;
          WHEN 't_rule4_bad_codes_and_accounts' THEN t_rule4_bad_codes_and_accounts;
          WHEN 't_rule5_materials' THEN t_rule5_materials;
          WHEN 't_rule6_report_lifecycle' THEN t_rule6_report_lifecycle;
          WHEN 't_roles_and_privacy' THEN t_roles_and_privacy;
          WHEN 't_identity_cleanliness' THEN t_identity_cleanliness;
          WHEN 't_audit_survives_rollback' THEN t_audit_survives_rollback;
          WHEN 't_analytics_known_history' THEN t_analytics_known_history;
          WHEN 't_automation_and_history' THEN t_automation_and_history;
          WHEN 't_console_corrections' THEN t_console_corrections;
          WHEN 't_answers_stay_in_area' THEN t_answers_stay_in_area;
          WHEN 't_random_walk' THEN t_random_walk(p_walk_steps, p_seed);
        END CASE;
        inv_pkg.assert_all(p_context => v_tests(i));
        g_checks := g_checks + 1;
      EXCEPTION
        WHEN OTHERS THEN
          v_msg := SUBSTR(SQLERRM || ' @ ' || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 1000);
      END;
      ROLLBACK TO SAVEPOINT test_start;
      app.set_dry_run(FALSE);
      release_output;
      clock_pkg.reset;
      INSERT INTO test_result (run_id, name, passed, message)
      VALUES (v_run, v_tests(i), CASE WHEN v_msg IS NULL THEN 'Y' ELSE 'N' END, v_msg);
      COMMIT;
      IF v_msg IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('  PASS ' || RPAD(v_tests(i), 34) || g_checks || ' checks');
      ELSE
        v_failed := v_failed + 1;
        DBMS_OUTPUT.PUT_LINE('  FAIL ' || v_tests(i) || ': ' || v_msg);
      END IF;
    END LOOP;
    RETURN v_failed;
  END;
END test_pkg;
/
