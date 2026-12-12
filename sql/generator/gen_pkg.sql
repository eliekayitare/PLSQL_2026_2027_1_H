-- generator: builds residents, sessions and attendance on top of the real
-- villages. It only goes through the public package APIs, under the role
-- that would do each step in real life, so every generated row has passed
-- the same rules a real one would. The same seed and dates give the same data:
-- random numbers are only drawn in PL/SQL, over rows in a fixed order, and
-- people are told apart by national ID, not by a sequence the tests also use.

-- What the simulation knows that the system must not: each resident's habit
-- and the token printed on the card they carry.
CREATE TABLE gen_resident (
  resident_id NUMBER PRIMARY KEY REFERENCES resident,
  propensity  NUMBER NOT NULL,
  token       VARCHAR2(64)
);

CREATE TABLE gen_village (
  village_id  NUMBER PRIMARY KEY REFERENCES village,
  leader_id   NUMBER NOT NULL REFERENCES app_user,
  officer_id  NUMBER NOT NULL REFERENCES app_user,
  district_factor NUMBER NOT NULL,
  monthly_trend   NUMBER NOT NULL
);

CREATE TABLE gen_fault (
  fault       VARCHAR2(30) NOT NULL,
  expected    NUMBER NOT NULL,
  got         NUMBER,
  session_id  NUMBER,
  CONSTRAINT gen_fault_ck CHECK (got IS NOT NULL)
);

CREATE OR REPLACE PACKAGE gen_pkg AS
  -- p_villages_per_sector villages in every sector (416 sectors -> all 30
  -- districts), p_months monthly sessions ending last month.
  -- If an earlier run stopped part-way, running again resumes it: people
  -- are kept, and months or villages that already have their session are skipped.
  PROCEDURE run(p_admin_username VARCHAR2, p_months PLS_INTEGER DEFAULT 12,
                p_villages_per_sector PLS_INTEGER DEFAULT 2, p_seed PLS_INTEGER DEFAULT 42);

  -- Last Saturday of the month containing p_day: the Umuganda day.
  FUNCTION umuganda_day(p_day DATE) RETURN DATE DETERMINISTIC;
END gen_pkg;
/

CREATE OR REPLACE PACKAGE BODY gen_pkg AS
  TYPE t_names IS TABLE OF VARCHAR2(30);
  g_surnames t_names := t_names('Uwimana', 'Mukamana', 'Niyonzima', 'Habimana', 'Uwase', 'Nshimiyimana',
    'Mukeshimana', 'Hakizimana', 'Ingabire', 'Niyonsaba', 'Mugisha', 'Iradukunda', 'Tuyishime',
    'Nyirahabimana', 'Bizimana', 'Uwamahoro', 'Ndayisaba', 'Mutoni', 'Kamanzi', 'Mukandayisenga',
    'Ntawukuriryayo', 'Umutoni', 'Twagirayezu', 'Nsengiyumva', 'Uwizeye', 'Manzi', 'Kayitesi',
    'Munyaneza', 'Ishimwe', 'Nkurunziza', 'Byiringiro', 'Gatete', 'Murekatete', 'Rukundo', 'Ndahiro');
  g_given_m t_names := t_names('Jean', 'Emmanuel', 'Eric', 'Patrick', 'Innocent', 'Claude', 'Jean Bosco',
    'Olivier', 'Theogene', 'Fidele', 'Damascene', 'Alexis', 'Pacifique', 'Didier', 'Samuel', 'Yves');
  g_given_f t_names := t_names('Marie', 'Alice', 'Claudine', 'Josiane', 'Diane', 'Esperance', 'Grace',
    'Solange', 'Chantal', 'Aline', 'Vestine', 'Beatha', 'Jeanne', 'Clarisse', 'Divine', 'Immaculee');

  g_nid_seq NUMBER := 0;
  g_admin   NUMBER;

  FUNCTION umuganda_day(p_day DATE) RETURN DATE DETERMINISTIC IS
    v_last DATE := LAST_DAY(TRUNC(p_day));
  BEGIN
    -- 2000-01-01 was a Saturday, which avoids NLS-dependent day names.
    RETURN v_last - MOD(v_last - DATE '2000-01-01', 7);
  END;

  FUNCTION rnd RETURN NUMBER IS BEGIN RETURN DBMS_RANDOM.VALUE; END;
  FUNCTION pick(p_list t_names) RETURN VARCHAR2 IS
  BEGIN
    RETURN p_list(TRUNC(DBMS_RANDOM.VALUE(1, p_list.COUNT + 1)));
  END;

  PROCEDURE at_time(p_day DATE, p_hours NUMBER) IS
  BEGIN
    clock_pkg.set_fixed(FROM_TZ(CAST(p_day AS TIMESTAMP) + NUMTODSINTERVAL(p_hours, 'HOUR'), 'Africa/Kigali'));
  END;

  -- Calls one API that must refuse and records whether the refusal had the
  -- expected code. The generator stops if any fault gets the wrong answer.
  PROCEDURE expect_refusal(p_fault VARCHAR2, p_expected NUMBER, p_session NUMBER, p_block VARCHAR2) IS
    v_code NUMBER;
    v_msg  VARCHAR2(600);
  BEGIN
    SAVEPOINT before_fault;
    BEGIN
      EXECUTE IMMEDIATE p_block;
      ROLLBACK TO before_fault;
      raise_application_error(-20098, 'Fault ' || p_fault || ' was accepted but must be refused.');
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE = -20098 THEN RAISE; END IF;
        v_code := SQLCODE;
        v_msg := SQLERRM;
        ROLLBACK TO before_fault;
        INSERT INTO gen_fault (fault, expected, got, session_id) VALUES (p_fault, p_expected, v_code, p_session);
        IF v_code <> p_expected THEN
          raise_application_error(-20097, 'Fault ' || p_fault || ' expected ' || p_expected || ' but got: ' || v_msg);
        END IF;
    END;
  END;

  FUNCTION new_resident(p_actor NUMBER, p_village NUMBER, p_propensity NUMBER) RETURN NUMBER IS
    v_gender CHAR(1) := CASE WHEN rnd < 0.52 THEN 'F' ELSE 'M' END;
    v_birth  DATE := clock_pkg.today - TRUNC(DBMS_RANDOM.VALUE(18 * 365.25, 65 * 365.25));
    v_nid    VARCHAR2(16);
    v_id     NUMBER;
  BEGIN
    g_nid_seq := g_nid_seq + 1;
    v_nid := '1' || TO_CHAR(v_birth, 'YYYY') || CASE v_gender WHEN 'M' THEN '8' ELSE '7' END
             || LPAD(g_nid_seq, 7, '0') || '0' || LPAD(MOD(g_nid_seq * 37, 100), 2, '0');
    v_id := identity_pkg.register_resident(p_actor, v_nid,
              pick(g_surnames) || ' ' || CASE v_gender WHEN 'M' THEN pick(g_given_m) ELSE pick(g_given_f) END,
              v_gender, v_birth, p_village);
    INSERT INTO gen_resident (resident_id, propensity, token)
    VALUES (v_id, p_propensity, identity_pkg.issue_qr(p_actor, v_id));
    RETURN v_id;
  END;

  FUNCTION habit RETURN NUMBER IS
    x NUMBER := rnd;
  BEGIN
    RETURN CASE WHEN x < 0.70 THEN DBMS_RANDOM.VALUE(0.85, 0.98)   -- regulars
                WHEN x < 0.92 THEN DBMS_RANDOM.VALUE(0.55, 0.80)   -- sometimes
                ELSE DBMS_RANDOM.VALUE(0.05, 0.30) END;            -- rarely come
  END;

  PROCEDURE setup_reference IS
    v NUMBER;
  BEGIN
    FOR m IN (SELECT 'Hoe' n, 'piece' u FROM dual UNION ALL SELECT 'Machete', 'piece' FROM dual
              UNION ALL SELECT 'Shovel', 'piece' FROM dual UNION ALL SELECT 'Wheelbarrow', 'piece' FROM dual
              UNION ALL SELECT 'Broom', 'piece' FROM dual UNION ALL SELECT 'Tree seedling', 'seedling' FROM dual
              UNION ALL SELECT 'Cement', 'bag' FROM dual UNION ALL SELECT 'Burnt brick', 'brick' FROM dual
              UNION ALL SELECT 'Gravel', 'cubic metre' FROM dual UNION ALL SELECT 'Work gloves', 'pair' FROM dual) LOOP
      v := ref_pkg.add_material(g_admin, m.n, m.u);
    END LOOP;
    ref_pkg.add_challenge_type(g_admin, 'LOW_TURNOUT', 'Low turnout');
    ref_pkg.add_challenge_type(g_admin, 'HEAVY_RAIN', 'Heavy rain');
    ref_pkg.add_challenge_type(g_admin, 'MISSING_TOOLS', 'Not enough tools');
    ref_pkg.add_challenge_type(g_admin, 'LATE_MATERIALS', 'Materials arrived late');
    ref_pkg.add_challenge_type(g_admin, 'LATE_START', 'Session started late');
    ref_pkg.add_challenge_type(g_admin, 'ACCESS', 'Work site hard to reach');
    ref_pkg.add_challenge_type(g_admin, 'INJURY', 'Minor injury on site');
  END;

  PROCEDURE setup_people(p_per_sector PLS_INTEGER, p_seed PLS_INTEGER) IS
    v_leader  NUMBER;
    v_officer NUMBER;
    v_res     NUMBER;
    v_user    NUMBER;
    v_n       PLS_INTEGER;
  BEGIN
    -- One officer per district, one per sector.
    FOR d IN (SELECT district_id, name FROM district ORDER BY district_id) LOOP
      v_officer := identity_pkg.create_user(g_admin, 'officer.d' || d.district_id,
                     'District officer, ' || d.name, 'AREA_OFFICER', p_district_id => d.district_id);
    END LOOP;

    FOR v IN (SELECT village_id, sector_id, district_id
                FROM (SELECT g.village_id, g.sector_id, g.district_id,
                             ROW_NUMBER() OVER (PARTITION BY g.sector_id ORDER BY ORA_HASH(g.village_id, 4294967295, p_seed)) rn
                        FROM v_village_geo g)
               WHERE rn <= p_per_sector ORDER BY village_id) LOOP
      SELECT MAX(user_id) INTO v_officer FROM app_user WHERE username = 'officer.s' || v.sector_id;
      IF v_officer IS NULL THEN
        v_officer := identity_pkg.create_user(g_admin, 'officer.s' || v.sector_id,
                       'Sector officer ' || v.sector_id, 'AREA_OFFICER', p_sector_id => v.sector_id);
      END IF;

      -- The leader is a resident of the village too.
      v_leader := identity_pkg.create_user(g_admin, 'leader.v' || v.village_id,
                    'Leader of village ' || v.village_id, 'VILLAGE_LEADER', p_village_id => v.village_id);
      v_res := new_resident(g_admin, v.village_id, 0.97);
      identity_pkg.link_account(g_admin, v_res, v_leader);

      INSERT INTO gen_village VALUES (v.village_id, v_leader, v_officer,
        0.88 + MOD(ORA_HASH(v.district_id, 1000, p_seed), 170) / 1000,     -- 0.88 .. 1.05
        (MOD(ORA_HASH(v.district_id, 1000, p_seed + 1), 31) - 12) / 1000); -- -1.2% .. +1.8% a month

      v_n := TRUNC(DBMS_RANDOM.VALUE(10, 30));
      FOR i IN 1 .. v_n LOOP
        v_res := new_resident(v_leader, v.village_id, habit);
        IF rnd < 0.1 THEN
          v_user := identity_pkg.create_user(g_admin, 'res.r' || v_res, 'Resident ' || v_res,
                      'RESIDENT', p_village_id => v.village_id);
          identity_pkg.link_account(g_admin, v_res, v_user);
        END IF;
      END LOOP;
      COMMIT;
    END LOOP;
  END;

  PROCEDURE run_session(gv gen_village%ROWTYPE, p_day DATE, p_month_no PLS_INTEGER, p_is_last BOOLEAN) IS
    v_session NUMBER;
    v_task    NUMBER;
    v_id      NUMBER;
    v_p       NUMBER;
    v_season  NUMBER := CASE WHEN TO_CHAR(p_day, 'MM') IN ('03', '04', '05', '10', '11') THEN 0.93 ELSE 1 END;
    v_rain    BOOLEAN := v_season < 1 AND rnd < 0.35;
    v_attended PLS_INTEGER := 0;
    v_expected PLS_INTEGER := 0;
    v_req     NUMBER;
    v_alloc   NUMBER;
    TYPE t_ids IS TABLE OF NUMBER;
    v_tasks   t_ids := t_ids();
    v_hours   NUMBER := 8;
    v_token   gen_resident.token%TYPE;
    v_code    NUMBER;
    v_salt    NUMBER := TRUNC(DBMS_RANDOM.VALUE(0, 4294967295));  -- shuffles this session's queue and materials
  BEGIN
    -- A week before: plan the session and its tasks.
    at_time(p_day - 7, 10);
    v_session := session_pkg.plan_session(gv.leader_id, gv.village_id, p_day);
    FOR i IN 1 .. TRUNC(DBMS_RANDOM.VALUE(1, 4)) LOOP
      v_id := TRUNC(DBMS_RANDOM.VALUE(1, 9));
      v_tasks.EXTEND;
      v_tasks(v_tasks.COUNT) := session_pkg.add_task(gv.leader_id, v_session,
        CASE v_id WHEN 1 THEN 'CLEANING' WHEN 2 THEN 'ROAD_REPAIR' WHEN 3 THEN 'TREE_PLANTING'
                  WHEN 4 THEN 'HOUSE_BUILDING' WHEN 5 THEN 'TERRACING' WHEN 6 THEN 'DRAINAGE'
                  WHEN 7 THEN 'CLASSROOM' ELSE 'CLEANING' END,
        CASE v_id WHEN 1 THEN 'Clean the market and the roadside' WHEN 2 THEN 'Fill potholes on the feeder road'
                  WHEN 3 THEN 'Plant trees along the hillside' WHEN 4 THEN 'Build a house for a vulnerable family'
                  WHEN 5 THEN 'Dig anti-erosion terraces' WHEN 6 THEN 'Clear the drainage channels'
                  WHEN 7 THEN 'Make bricks for the school classroom' ELSE 'Clean the health centre grounds' END);
    END LOOP;

    -- The day itself: a resident who never came is not yet a fault.
    expect_refusal('OPEN_EARLY', err_pkg.c_wrong_date, v_session,
      'BEGIN session_pkg.open_session(' || gv.leader_id || ', ' || v_session || '); END;');
    at_time(p_day, 7.5);
    session_pkg.open_session(gv.leader_id, v_session);

    FOR r IN (SELECT gr.resident_id, gr.propensity, gr.token
                FROM gen_resident gr JOIN resident re ON re.resident_id = gr.resident_id
               WHERE re.village_id = gv.village_id AND re.is_active = 'Y' AND re.registered_on <= p_day
               ORDER BY ORA_HASH(re.national_id, 4294967295, v_salt), re.national_id) LOOP
      v_expected := v_expected + 1;
      v_p := r.propensity * gv.district_factor * v_season * (1 + gv.monthly_trend * p_month_no)
             * CASE WHEN v_rain THEN 0.8 ELSE 1 END;
      IF rnd < v_p THEN
        v_hours := LEAST(v_hours + DBMS_RANDOM.VALUE(0, 0.05), 10.9);
        at_time(p_day, v_hours);
        v_token := r.token;   -- the card in the resident's hand
        BEGIN
          v_id := session_pkg.scan_qr(gv.leader_id, v_session, v_token);
          v_attended := v_attended + 1;
        EXCEPTION
          WHEN OTHERS THEN
            IF SQLCODE <> err_pkg.c_qr_expired THEN RAISE; END IF;
            v_code := SQLCODE;
            -- Card expired: recorded as a refused scan, the leader issues a new
            -- card on the spot and scans again.
            INSERT INTO gen_fault (fault, expected, got, session_id)
            VALUES ('EXPIRED_CARD', err_pkg.c_qr_expired, v_code, v_session);
            v_token := identity_pkg.issue_qr(gv.leader_id, r.resident_id);
            UPDATE gen_resident SET token = v_token WHERE resident_id = r.resident_id;
            v_id := session_pkg.scan_qr(gv.leader_id, v_session, v_token);
            v_attended := v_attended + 1;
        END;
        -- Now and then someone queues twice.
        IF rnd < 0.01 THEN
          expect_refusal('DOUBLE_SCAN', err_pkg.c_already_scanned, v_session,
            'DECLARE x NUMBER; BEGIN x := session_pkg.scan_qr(' || gv.leader_id || ', ' || v_session
            || ', ''' || v_token || '''); END;');
        END IF;
      END IF;
    END LOOP;

    IF rnd < 0.05 THEN
      expect_refusal('FORGED_CARD', err_pkg.c_qr_invalid, v_session,
        'DECLARE x NUMBER; BEGIN x := session_pkg.scan_qr(' || gv.leader_id || ', ' || v_session
        || ', ''UMG1-' || LOWER(DBMS_RANDOM.STRING('X', 32)) || '''); END;');
    END IF;
    IF rnd < 0.03 THEN
      expect_refusal('OFFICER_SCANS', err_pkg.c_role_denied, v_session,
        'DECLARE x NUMBER; BEGIN x := session_pkg.scan_qr(' || gv.officer_id || ', ' || v_session
        || ', ''anything''); END;');
    END IF;

    -- Outcomes of the work.
    FOR i IN 1 .. v_tasks.COUNT LOOP
      session_pkg.set_task_status(gv.leader_id, v_tasks(i),
        CASE WHEN rnd < 0.82 * CASE WHEN v_rain THEN 0.7 ELSE 1 END THEN 'COMPLETED' ELSE 'NOT_DONE' END);
    END LOOP;
    FOR m IN (SELECT material_id FROM material ORDER BY ORA_HASH(name, 4294967295, v_salt), name FETCH FIRST 3 ROWS ONLY) LOOP
      v_req   := TRUNC(DBMS_RANDOM.VALUE(2, 30));
      v_alloc := CASE WHEN rnd < 0.25 THEN TRUNC(v_req * DBMS_RANDOM.VALUE(0.3, 0.9)) ELSE v_req END;
      IF rnd < 0.02 THEN
        expect_refusal('OVERUSE', err_pkg.c_over_allocation, v_session,
          'BEGIN session_pkg.record_material(' || gv.leader_id || ', ' || v_session || ', ' || m.material_id
          || ', ' || v_req || ', ' || v_alloc || ', ' || (v_alloc + 1) || '); END;');
      END IF;
      session_pkg.record_material(gv.leader_id, v_session, m.material_id, v_req, v_alloc,
                                  TRUNC(v_alloc * DBMS_RANDOM.VALUE(0.6, 1.0)));
      IF v_alloc < v_req AND rnd < 0.5 THEN
        v_id := session_pkg.add_challenge(gv.leader_id, v_session, 'MISSING_TOOLS', 'Allocated less than requested');
      END IF;
    END LOOP;
    IF v_rain THEN
      v_id := session_pkg.add_challenge(gv.leader_id, v_session, 'HEAVY_RAIN');
    END IF;
    IF v_expected > 0 AND v_attended < 0.6 * v_expected THEN
      v_id := session_pkg.add_challenge(gv.leader_id, v_session, 'LOW_TURNOUT',
                v_attended || ' of ' || v_expected || ' residents came');
    END IF;
    IF rnd < 0.08 THEN
      v_id := session_pkg.add_challenge(gv.leader_id, v_session,
                CASE TRUNC(DBMS_RANDOM.VALUE(1, 5)) WHEN 1 THEN 'LATE_MATERIALS' WHEN 2 THEN 'LATE_START'
                                                    WHEN 3 THEN 'ACCESS' ELSE 'INJURY' END);
    END IF;

    at_time(p_day, 11.5);
    session_pkg.close_session(gv.leader_id, v_session);
    expect_refusal('SCAN_AFTER_CLOSE', err_pkg.c_session_not_open, v_session,
      'DECLARE x NUMBER; BEGIN x := session_pkg.scan_qr(' || gv.leader_id || ', ' || v_session || ', ''late''); END;');

    -- Report, review, and sometimes a rejection and a second round.
    IF v_attended = 0 OR (p_is_last AND rnd < 0.3) THEN
      COMMIT;
      RETURN;  -- left unsubmitted
    END IF;
    at_time(p_day, 15);
    report_pkg.submit_report(gv.leader_id, v_session, v_attended || ' residents took part.');
    IF p_is_last AND rnd < 0.4 THEN
      COMMIT;
      RETURN;  -- still waiting for the officer
    END IF;
    at_time(p_day + 2, 10);
    IF rnd < 0.05 THEN
      report_pkg.reject_report(gv.officer_id, v_session, 'Material quantities look wrong; please check.');
      at_time(p_day + 3, 9);
      SELECT MIN(material_id) INTO v_id FROM session_material WHERE session_id = v_session;
      session_pkg.record_material(gv.leader_id, v_session, v_id, 0, 0, 0);
      report_pkg.submit_report(gv.leader_id, v_session, v_attended || ' residents took part (corrected).');
      at_time(p_day + 4, 10);
    END IF;
    report_pkg.approve_report(gv.officer_id, v_session);
    expect_refusal('EDIT_APPROVED', err_pkg.c_report_locked, v_session,
      'DECLARE x NUMBER; BEGIN x := session_pkg.add_challenge(' || gv.leader_id || ', ' || v_session
      || ', ''INJURY''); END;');
    COMMIT;
  END;

  PROCEDURE run(p_admin_username VARCHAR2, p_months PLS_INTEGER DEFAULT 12,
                p_villages_per_sector PLS_INTEGER DEFAULT 2, p_seed PLS_INTEGER DEFAULT 42) IS
    v_today DATE;
    v_first DATE;
    v_day   DATE;
    v_valid app_setting.value%TYPE;
    v_token gen_resident.token%TYPE;
    v_done  NUMBER;
    v_gv    NUMBER;
  BEGIN
    DBMS_RANDOM.SEED(p_seed);
    clock_pkg.reset;
    v_today := clock_pkg.today;
    SELECT user_id INTO g_admin FROM app_user WHERE username = p_admin_username;
    SELECT NVL(MAX(TO_NUMBER(SUBSTR(national_id, 7, 7))), 0) INTO g_nid_seq FROM resident;
    v_first := umuganda_day(ADD_MONTHS(v_today, -p_months));
    IF umuganda_day(v_today) < v_today THEN
      v_first := umuganda_day(ADD_MONTHS(v_today, -p_months + 1));
    END IF;

    SELECT COUNT(*) INTO v_done FROM gen_village;
    IF v_done > 0 THEN
      DBMS_OUTPUT.PUT_LINE('  resuming: ' || v_done || ' villages already set up');
      GOTO sessions;
    END IF;

    -- Residents register about six weeks before the first session; a few get
    -- short-lived cards so expired-card scans happen during the year.
    at_time(v_first - 45, 9);
    setup_reference;
    SELECT value INTO v_valid FROM app_setting WHERE name = 'QR_VALID_DAYS';
    setup_people(p_villages_per_sector, p_seed);
    UPDATE app_setting SET value = '150' WHERE name = 'QR_VALID_DAYS';
    FOR r IN (SELECT gr.resident_id, gv.leader_id FROM gen_resident gr
                JOIN resident re ON re.resident_id = gr.resident_id
                JOIN gen_village gv ON gv.village_id = re.village_id
               WHERE ORA_HASH(re.national_id, 99, p_seed) < 3 AND re.user_id IS NULL) LOOP
      v_token := identity_pkg.issue_qr(r.leader_id, r.resident_id);
      UPDATE gen_resident SET token = v_token WHERE resident_id = r.resident_id;
    END LOOP;
    UPDATE app_setting SET value = v_valid WHERE name = 'QR_VALID_DAYS';
    COMMIT;

    <<sessions>>
    FOR m IN 0 .. p_months - 1 LOOP
      v_day := umuganda_day(ADD_MONTHS(v_first, m));
      EXIT WHEN v_day >= v_today;
      SELECT COUNT(*) INTO v_done FROM umuganda_session s JOIN gen_village gv ON gv.village_id = s.village_id
       WHERE s.session_date = v_day;
      SELECT COUNT(*) INTO v_gv FROM gen_village;
      CONTINUE WHEN v_done = v_gv;
      -- People move away and newcomers arrive between sessions (once a month).
      at_time(v_day - 10, 9);
      FOR gv IN (SELECT * FROM gen_village WHERE v_done = 0 ORDER BY village_id) LOOP
        FOR r IN (SELECT re.resident_id FROM resident re
                   WHERE re.village_id = gv.village_id AND re.is_active = 'Y' AND re.user_id IS NULL
                   ORDER BY re.national_id) LOOP
          IF rnd < 0.008 THEN
            identity_pkg.set_resident_active(gv.leader_id, r.resident_id, FALSE);
          END IF;
        END LOOP;
        IF rnd < 0.3 THEN
          DECLARE x NUMBER; BEGIN x := new_resident(gv.leader_id, gv.village_id, habit); END;
        END IF;
      END LOOP;
      COMMIT;

      FOR gv IN (SELECT * FROM gen_village g
                  WHERE NOT EXISTS (SELECT 1 FROM umuganda_session s
                                     WHERE s.village_id = g.village_id AND s.session_date = v_day)
                  ORDER BY village_id) LOOP
        run_session(gv, v_day, m, m = p_months - 1 OR umuganda_day(ADD_MONTHS(v_first, m + 1)) >= v_today);
      END LOOP;
      DBMS_OUTPUT.PUT_LINE('  month ' || TO_CHAR(v_day, 'YYYY-MM-DD') || ' done');
    END LOOP;
    clock_pkg.reset;
    COMMIT;
  END;
END gen_pkg;
/
