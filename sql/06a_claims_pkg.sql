-- Phase 4: claims package (run as CROPINS, with F5, after 05a)
--
-- process_season: creates a PENDING claim for every policy of a finished season
--   whose season rainfall is below its trigger (rules 3 and 4). Uses a cursor with
--   BULK COLLECT ... LIMIT and inserts each batch with FORALL.
-- decide_claim: a claims officer approves or rejects a claim, with a reason.
--   Rule 5: not on the officer's own policy; a decided claim cannot be changed.
--
-- Error codes: -20301 season not finished / no rainfall data, -20302 bad decision,
--   -20303 reason missing, -20304 claim not found, -20305 claim already decided,
--   -20306 officer's own policy (rule 5)

CREATE OR REPLACE PACKAGE claims_pkg AS
  PROCEDURE process_season (p_username       IN  VARCHAR2,
                            p_season_id      IN  NUMBER,
                            p_claims_created OUT NUMBER);

  PROCEDURE decide_claim (p_username IN VARCHAR2,
                          p_claim_id IN NUMBER,
                          p_decision IN VARCHAR2,   -- 'APPROVED' or 'REJECTED'
                          p_reason   IN VARCHAR2);
END claims_pkg;
/

CREATE OR REPLACE PACKAGE BODY claims_pkg AS

  -- write a refused attempt to the audit log even if the caller rolls back
  PROCEDURE log_denied (p_username VARCHAR2, p_claim_id NUMBER, p_reason VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    INSERT INTO audit_log (table_name, record_id, action, new_value, changed_by)
    VALUES ('CLAIM', p_claim_id, 'DENIED', SUBSTR(p_reason, 1, 1000),
            SUBSTR(NVL(p_username, '(none)'), 1, 100));
    COMMIT;
  END log_denied;

  PROCEDURE process_season (p_username       IN  VARCHAR2,
                            p_season_id      IN  NUMBER,
                            p_claims_created OUT NUMBER) IS
    TYPE t_num IS TABLE OF NUMBER        INDEX BY PLS_INTEGER;
    TYPE t_vc  IS TABLE OF VARCHAR2(1000) INDEX BY PLS_INTEGER;

    CURSOR c_pol (p_season NUMBER) IS
      SELECT v.policy_id, v.season_rainfall_mm, v.trigger_mm, v.exit_mm,
             v.sum_insured, v.payout_cap_pct
        FROM v_policy_season_rainfall v
       WHERE v.season_id = p_season
         AND v.season_rainfall_mm < v.trigger_mm
         AND NOT EXISTS (SELECT 1 FROM claim c WHERE c.policy_id = v.policy_id);

    TYPE t_rows IS TABLE OF c_pol%ROWTYPE;
    l_rows  t_rows;
    l_pol   t_num;
    l_rain  t_num;
    l_trig  t_num;
    l_exit  t_num;
    l_sum   t_num;
    l_pay   t_num;
    l_expl  t_vc;
    v_uid   NUMBER;
    v_role  VARCHAR2(30);
    v_ok    NUMBER;
  BEGIN
    auth_pkg.check_access(p_username, 'ADMIN,CLAIMS_OFFICER', v_uid, v_role);
    p_claims_created := 0;

    -- the season must be finished and covered by rainfall data
    SELECT COUNT(*) INTO v_ok
      FROM season s
     WHERE s.season_id = p_season_id
       AND s.end_date <= (SELECT MAX(obs_date) FROM rainfall_daily);
    IF v_ok = 0 THEN
      RAISE_APPLICATION_ERROR(-20301,
        'Season ' || p_season_id || ' does not exist, has not finished, or has no rainfall data yet.');
    END IF;

    OPEN c_pol(p_season_id);
    LOOP
      FETCH c_pol BULK COLLECT INTO l_rows LIMIT 100;
      EXIT WHEN l_rows.COUNT = 0;

      FOR i IN 1 .. l_rows.COUNT LOOP
        l_pol(i)  := l_rows(i).policy_id;
        l_rain(i) := l_rows(i).season_rainfall_mm;
        l_trig(i) := l_rows(i).trigger_mm;
        l_exit(i) := l_rows(i).exit_mm;
        l_sum(i)  := l_rows(i).sum_insured;
        l_pay(i)  := calc_payout(l_rows(i).sum_insured, l_rows(i).trigger_mm,
                                 l_rows(i).exit_mm, l_rows(i).season_rainfall_mm,
                                 l_rows(i).payout_cap_pct);
        l_expl(i) := 'Season rainfall was ' || TO_CHAR(l_rain(i), 'FM9990.0')
                  || ' mm, below the trigger of ' || TO_CHAR(l_trig(i), 'FM9990.0')
                  || ' mm. The payout is ' || TO_CHAR(ROUND(l_pay(i) / l_sum(i) * 100, 1), 'FM990.0')
                  || '% of the sum insured (full payout at ' || TO_CHAR(l_exit(i), 'FM9990.0')
                  || ' mm or less).';
      END LOOP;

      FORALL i IN 1 .. l_rows.COUNT
        INSERT INTO claim (policy_id, season_rainfall_mm, trigger_mm, exit_mm,
                           sum_insured, payout_amount, status, explanation)
        VALUES (l_pol(i), l_rain(i), l_trig(i), l_exit(i),
                l_sum(i), l_pay(i), 'PENDING', l_expl(i));

      p_claims_created := p_claims_created + l_rows.COUNT;
    END LOOP;
    CLOSE c_pol;

    COMMIT;
  END process_season;

  PROCEDURE decide_claim (p_username IN VARCHAR2,
                          p_claim_id IN NUMBER,
                          p_decision IN VARCHAR2,
                          p_reason   IN VARCHAR2) IS
    v_uid            NUMBER;
    v_role           VARCHAR2(30);
    v_status         claim.status%TYPE;
    v_policy_farmer  NUMBER;
    v_officer_farmer NUMBER;
  BEGIN
    auth_pkg.check_access(p_username, 'CLAIMS_OFFICER', v_uid, v_role);

    IF p_decision IS NULL OR p_decision NOT IN ('APPROVED', 'REJECTED') THEN
      RAISE_APPLICATION_ERROR(-20302, 'Decision must be APPROVED or REJECTED.');
    END IF;
    IF TRIM(p_reason) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20303, 'A reason is required for every decision.');
    END IF;

    -- lock the claim while it is being decided
    BEGIN
      SELECT c.status, p.farmer_id
        INTO v_status, v_policy_farmer
        FROM claim c JOIN policy p ON p.policy_id = c.policy_id
       WHERE c.claim_id = p_claim_id
         FOR UPDATE OF c.status;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20304, 'Claim ' || p_claim_id || ' does not exist.');
    END;

    IF v_status <> 'PENDING' THEN
      RAISE_APPLICATION_ERROR(-20305,
        'Claim ' || p_claim_id || ' is already ' || v_status || ' and cannot be changed.');
    END IF;

    -- rule 5: no decision on the officer's own policy
    SELECT farmer_id INTO v_officer_farmer FROM user_account WHERE user_id = v_uid;
    IF v_officer_farmer IS NOT NULL AND v_officer_farmer = v_policy_farmer THEN
      log_denied(p_username, p_claim_id, 'Conflict of interest: claims officer tried to decide a claim on their own policy.');
      RAISE_APPLICATION_ERROR(-20306,
        'A claims officer cannot decide a claim on their own policy.');
    END IF;

    UPDATE claim
       SET status          = p_decision,
           decided_by      = v_uid,
           decision_reason = p_reason,
           decided_at      = SYSTIMESTAMP
     WHERE claim_id = p_claim_id;

    COMMIT;
  END decide_claim;

END claims_pkg;
/

SHOW ERRORS PACKAGE BODY claims_pkg
