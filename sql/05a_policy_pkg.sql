-- Phase 4: buying a policy (rule 1). Run as CROPINS, with F5, once.

-- ---------------------------------------------------------------
-- 1. A future season so a valid purchase can be demonstrated
--    (all seasons 2016-2025 have already started). Terms are copied
--    from Season B 2025. NOT EXISTS makes the script safe to re-run.
-- ---------------------------------------------------------------
INSERT INTO season (season_code, season_year, start_date, end_date)
SELECT 'B', 2027, DATE '2027-02-01', DATE '2027-06-30' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM season WHERE season_code = 'B' AND season_year = 2027);

INSERT INTO product_term (product_id, season_id, trigger_mm, exit_mm, max_sum_insured, payout_cap_pct)
SELECT t.product_id, ns.season_id, t.trigger_mm, t.exit_mm, t.max_sum_insured, t.payout_cap_pct
FROM product_term t
JOIN season os ON os.season_id = t.season_id AND os.season_code = 'B' AND os.season_year = 2025
JOIN season ns ON ns.season_code = 'B' AND ns.season_year = 2027
WHERE NOT EXISTS (SELECT 1 FROM product_term x
                  WHERE x.product_id = t.product_id AND x.season_id = ns.season_id);
COMMIT;

-- ---------------------------------------------------------------
-- 2. Rainfall view: only seasons that have ended AND have rainfall data,
--    so future-season policies are not counted as "zero rainfall".
-- ---------------------------------------------------------------
CREATE OR REPLACE VIEW v_policy_season_rainfall AS
SELECT p.policy_id, p.farmer_id, p.season_id, p.district_id, p.sum_insured,
       t.trigger_mm, t.exit_mm, t.payout_cap_pct,
       s.start_date, s.end_date,
       (SELECT NVL(SUM(r.rain_mm), 0)
          FROM rainfall_daily r
         WHERE r.district_id = p.district_id
           AND r.obs_date BETWEEN s.start_date AND s.end_date) AS season_rainfall_mm
FROM policy p
JOIN product_term t ON t.term_id   = p.term_id
JOIN season s       ON s.season_id = p.season_id
WHERE s.end_date <= (SELECT MAX(obs_date) FROM rainfall_daily);

-- ---------------------------------------------------------------
-- 3. policy_pkg.buy_policy
--    Error codes: -20201 season not found, -20202 too late (rule 1),
--    -20203 no terms for district/season, -20204 sum insured not allowed,
--    -20205 unknown crop, -20206 duplicate policy (rule 1)
-- ---------------------------------------------------------------
CREATE OR REPLACE PACKAGE policy_pkg AS
  PROCEDURE buy_policy (p_username    IN VARCHAR2,
                        p_farmer_id   IN NUMBER,
                        p_crop_id     IN NUMBER,
                        p_season_id   IN NUMBER,
                        p_sum_insured IN NUMBER,
                        p_policy_id   OUT NUMBER);
END policy_pkg;
/

CREATE OR REPLACE PACKAGE BODY policy_pkg AS

  PROCEDURE buy_policy (p_username    IN VARCHAR2,
                        p_farmer_id   IN NUMBER,
                        p_crop_id     IN NUMBER,
                        p_season_id   IN NUMBER,
                        p_sum_insured IN NUMBER,
                        p_policy_id   OUT NUMBER) IS
    v_uid        NUMBER;
    v_role       VARCHAR2(30);
    v_start      DATE;
    v_district   NUMBER;
    v_term_id    NUMBER;
    v_max_sum    NUMBER;
    v_crop_count NUMBER;
  BEGIN
    -- who is acting, and may they do this for this farmer?
    auth_pkg.check_access(p_username, 'MANAGER', v_uid, v_role);
    auth_pkg.check_farmer_scope(p_username, p_farmer_id);

    -- the season must exist
    BEGIN
      SELECT start_date INTO v_start FROM season WHERE season_id = p_season_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20201, 'Season ' || p_season_id || ' does not exist.');
    END;

    -- rule 1: bought before the season starts
    IF SYSDATE >= v_start THEN
      RAISE_APPLICATION_ERROR(-20202,
        'A policy must be bought before its season starts. This season started on '
        || TO_CHAR(v_start, 'DD-Mon-YYYY') || '.');
    END IF;

    -- the crop must exist
    SELECT COUNT(*) INTO v_crop_count FROM crop WHERE crop_id = p_crop_id;
    IF v_crop_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20205, 'Crop ' || p_crop_id || ' does not exist.');
    END IF;

    -- find the terms of the farmer's district product for this season
    SELECT district_id INTO v_district FROM farmer WHERE farmer_id = p_farmer_id;
    BEGIN
      SELECT t.term_id, t.max_sum_insured
        INTO v_term_id, v_max_sum
        FROM product_term t
        JOIN product p           ON p.product_id = t.product_id
        JOIN district_location d ON p.product_name LIKE d.district_name || '%'
       WHERE d.district_id = v_district
         AND t.season_id   = p_season_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20203,
        'No insurance product terms exist for this farmer''s district and season.');
    END;

    -- sum insured must be positive and within the product maximum
    IF p_sum_insured IS NULL OR p_sum_insured <= 0 OR p_sum_insured > v_max_sum THEN
      RAISE_APPLICATION_ERROR(-20204,
        'Sum insured must be above 0 and at most ' || v_max_sum || '.');
    END IF;

    -- rule 1: one policy per farmer, crop and season (unique constraint uq_policy_rule1)
    BEGIN
      INSERT INTO policy (farmer_id, crop_id, term_id, season_id, district_id, sum_insured)
      VALUES (p_farmer_id, p_crop_id, v_term_id, p_season_id, v_district, p_sum_insured)
      RETURNING policy_id INTO p_policy_id;
    EXCEPTION WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20206,
        'This farmer already has a policy for this crop and season: only one policy per farmer, crop and season.');
    END;

    COMMIT;
  END buy_policy;

END policy_pkg;
/

SHOW ERRORS PACKAGE BODY policy_pkg
