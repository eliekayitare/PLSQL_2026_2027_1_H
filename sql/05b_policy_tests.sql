-- Phase 4: tests for policy_pkg.buy_policy (run as CROPINS with F5, after 05a)
-- Tests 2-7 are SUPPOSED to fail: that is the proof that each rule works.
-- Farmer 1 is in Huye (manager_huye's cooperative), farmer 11 is in Musanze.

-- 1. Valid purchase before Season B 2027 starts: succeeds
DECLARE v_crop NUMBER; v_season NUMBER; v_policy NUMBER;
BEGIN
  SELECT crop_id INTO v_crop FROM crop WHERE crop_name = 'Maize';
  SELECT season_id INTO v_season FROM season WHERE season_code = 'B' AND season_year = 2027;
  policy_pkg.buy_policy('manager_huye', 1, v_crop, v_season, 200000, v_policy);
END;
/
-- 2. Same purchase again: ORA-20206 (one policy per farmer, crop and season)
DECLARE v_crop NUMBER; v_season NUMBER; v_policy NUMBER;
BEGIN
  SELECT crop_id INTO v_crop FROM crop WHERE crop_name = 'Maize';
  SELECT season_id INTO v_season FROM season WHERE season_code = 'B' AND season_year = 2027;
  policy_pkg.buy_policy('manager_huye', 1, v_crop, v_season, 200000, v_policy);
END;
/
-- 3. Huye manager buying for a Musanze farmer: ORA-20104
DECLARE v_crop NUMBER; v_season NUMBER; v_policy NUMBER;
BEGIN
  SELECT crop_id INTO v_crop FROM crop WHERE crop_name = 'Maize';
  SELECT season_id INTO v_season FROM season WHERE season_code = 'B' AND season_year = 2027;
  policy_pkg.buy_policy('manager_huye', 11, v_crop, v_season, 200000, v_policy);
END;
/
-- 4. A farmer trying to buy a policy: ORA-20103 (only managers may)
DECLARE v_crop NUMBER; v_season NUMBER; v_policy NUMBER;
BEGIN
  SELECT crop_id INTO v_crop FROM crop WHERE crop_name = 'Maize';
  SELECT season_id INTO v_season FROM season WHERE season_code = 'B' AND season_year = 2027;
  policy_pkg.buy_policy('farmer01', 1, v_crop, v_season, 200000, v_policy);
END;
/
-- 5. Buying for a season that already started (B 2025): ORA-20202
DECLARE v_crop NUMBER; v_season NUMBER; v_policy NUMBER;
BEGIN
  SELECT crop_id INTO v_crop FROM crop WHERE crop_name = 'Beans';
  SELECT season_id INTO v_season FROM season WHERE season_code = 'B' AND season_year = 2025;
  policy_pkg.buy_policy('manager_huye', 1, v_crop, v_season, 200000, v_policy);
END;
/
-- 6. Sum insured above the 300000 maximum: ORA-20204
DECLARE v_crop NUMBER; v_season NUMBER; v_policy NUMBER;
BEGIN
  SELECT crop_id INTO v_crop FROM crop WHERE crop_name = 'Beans';
  SELECT season_id INTO v_season FROM season WHERE season_code = 'B' AND season_year = 2027;
  policy_pkg.buy_policy('manager_huye', 1, v_crop, v_season, 500000, v_policy);
END;
/
-- 7. Inactive account: ORA-20102
DECLARE v_crop NUMBER; v_season NUMBER; v_policy NUMBER;
BEGIN
  SELECT crop_id INTO v_crop FROM crop WHERE crop_name = 'Maize';
  SELECT season_id INTO v_season FROM season WHERE season_code = 'B' AND season_year = 2027;
  policy_pkg.buy_policy('farmer04', 3, v_crop, v_season, 200000, v_policy);
END;
/

-- Results: exactly ONE new policy (test 1) and 3 new DENIED rows (tests 3, 4, 7)
SELECT p.policy_id, f.full_name, s.season_code || ' ' || s.season_year AS season,
       p.sum_insured, p.purchase_date, p.is_simulated
FROM policy p JOIN farmer f ON f.farmer_id = p.farmer_id
              JOIN season s ON s.season_id = p.season_id
WHERE s.season_year = 2027;

SELECT COUNT(*) AS denied_rows FROM audit_log WHERE action = 'DENIED';   -- 5 before + 3 = 8
