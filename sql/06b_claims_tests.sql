-- Phase 4: tests for claims_pkg (run as CROPINS with F5, after 06a)
-- Tests marked "SUPPOSED to fail" are the proof that each rule works.

-- 1. Create the claims for every finished season (19 seasons): succeeds
DECLARE v_n NUMBER;
BEGIN
  FOR s IN (SELECT season_id FROM season
             WHERE end_date <= (SELECT MAX(obs_date) FROM rainfall_daily)
             ORDER BY season_id) LOOP
    claims_pkg.process_season('admin1', s.season_id, v_n);
  END LOOP;
END;
/
-- Expect 160 claims, total payout 23139559 (same as the earlier policy check)
SELECT COUNT(*) AS claims, ROUND(SUM(payout_amount)) AS total_payout FROM claim;

-- 2. Run it again: rule 3 (one claim per policy), so nothing new is created
DECLARE v_n NUMBER;
BEGIN
  FOR s IN (SELECT season_id FROM season
             WHERE end_date <= (SELECT MAX(obs_date) FROM rainfall_daily)) LOOP
    claims_pkg.process_season('admin1', s.season_id, v_n);
  END LOOP;
END;
/
SELECT COUNT(*) AS claims_after_second_run FROM claim;      -- still 160

-- 3. A farmer trying to create claims: ORA-20103 (SUPPOSED to fail)
DECLARE v_n NUMBER; v_season NUMBER;
BEGIN
  SELECT MIN(season_id) INTO v_season FROM season;
  claims_pkg.process_season('farmer01', v_season, v_n);
END;
/
-- 4. A season that has not finished (B 2027): ORA-20301 (SUPPOSED to fail)
DECLARE v_n NUMBER; v_season NUMBER;
BEGIN
  SELECT season_id INTO v_season FROM season WHERE season_code = 'B' AND season_year = 2027;
  claims_pkg.process_season('admin1', v_season, v_n);
END;
/
-- 5. Rule 5: an officer who is also Farmer 30 decides a claim on their own policy: ORA-20306
DECLARE v_claim NUMBER;
BEGIN
  SELECT MIN(c.claim_id) INTO v_claim
    FROM claim c JOIN policy p ON p.policy_id = c.policy_id
   WHERE p.farmer_id = 30;
  claims_pkg.decide_claim('officer_farmer', v_claim, 'APPROVED', 'Looks fine');
END;
/
-- 6. Invalid decision: ORA-20302
DECLARE v_claim NUMBER;
BEGIN
  SELECT MIN(claim_id) INTO v_claim FROM claim WHERE status = 'PENDING';
  claims_pkg.decide_claim('officer1', v_claim, 'MAYBE', 'unsure');
END;
/
-- 7. No reason given: ORA-20303
DECLARE v_claim NUMBER;
BEGIN
  SELECT MIN(claim_id) INTO v_claim FROM claim WHERE status = 'PENDING';
  claims_pkg.decide_claim('officer1', v_claim, 'APPROVED', '   ');
END;
/
-- 8. A manager trying to decide a claim: ORA-20103
DECLARE v_claim NUMBER;
BEGIN
  SELECT MIN(claim_id) INTO v_claim FROM claim WHERE status = 'PENDING';
  claims_pkg.decide_claim('manager_huye', v_claim, 'APPROVED', 'not my job');
END;
/
-- 9. A normal approval by officer1 (on a policy that is not Farmer 30's): succeeds
DECLARE v_claim NUMBER;
BEGIN
  SELECT MIN(c.claim_id) INTO v_claim
    FROM claim c JOIN policy p ON p.policy_id = c.policy_id
   WHERE c.status = 'PENDING' AND p.farmer_id <> 30;
  claims_pkg.decide_claim('officer1', v_claim, 'APPROVED', 'Rainfall data verified against the trigger.');
END;
/
-- 10. Try to change that approved claim: ORA-20305 (an approved payout cannot be edited)
DECLARE v_claim NUMBER;
BEGIN
  SELECT MIN(claim_id) INTO v_claim FROM claim WHERE status = 'APPROVED';
  claims_pkg.decide_claim('officer1', v_claim, 'REJECTED', 'changed my mind');
END;
/

-- Results
SELECT status, COUNT(*) AS claims, ROUND(SUM(payout_amount)) AS total_payout
FROM claim GROUP BY status ORDER BY status;                 -- APPROVED 1, PENDING 159

SELECT claim_id, status, payout_amount, decision_reason
FROM claim WHERE status <> 'PENDING';

SELECT claim_id, payout_amount, explanation FROM claim ORDER BY claim_id FETCH FIRST 3 ROWS ONLY;

SELECT audit_id, record_id, changed_by, new_value
FROM audit_log WHERE table_name = 'CLAIM' ORDER BY audit_id;   -- the rule 5 attempt
