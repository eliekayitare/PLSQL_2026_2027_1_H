-- =====================================================================
-- 04_seed_data.sql
-- Reference data and SIMULATED data for the rainfall index insurance system.
-- Run as CROPINS, after 01_schema.sql, 02_districts.sql and the rainfall
-- load (03a-03c), and BEFORE 05a_policy_pkg.sql.
-- Run it once only on an empty schema (re-running gives ORA-00001).
--
-- Only the rainfall is real. Cooperatives, farmers, user accounts,
-- products, terms and policies are simulated and named "(simulated)".
-- Demo password for every account: Demo#2026, stored only as a SHA-256 hash.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Reference data: roles, crops, seasons
--    Season A: 1 Sep to 31 Jan (2016-2024). Season B: 1 Feb to 30 Jun (2016-2025).
--    Season B 2027 is added later, in 05a_policy_pkg.sql.
-- ---------------------------------------------------------------------
INSERT INTO role (role_name)
SELECT 'FARMER' FROM dual UNION ALL
SELECT 'MANAGER' FROM dual UNION ALL
SELECT 'UNDERWRITER' FROM dual UNION ALL
SELECT 'CLAIMS_OFFICER' FROM dual UNION ALL
SELECT 'ADMIN' FROM dual;

INSERT INTO crop (crop_name)
SELECT 'Maize' FROM dual UNION ALL
SELECT 'Beans' FROM dual UNION ALL
SELECT 'Sorghum' FROM dual UNION ALL
SELECT 'Irish potato' FROM dual UNION ALL
SELECT 'Rice' FROM dual;

INSERT INTO season (season_code, season_year, start_date, end_date)
SELECT 'A', 2015 + LEVEL,
       ADD_MONTHS(DATE '2016-09-01', 12 * (LEVEL - 1)),
       ADD_MONTHS(DATE '2017-01-31', 12 * (LEVEL - 1))
FROM dual CONNECT BY LEVEL <= 9;

INSERT INTO season (season_code, season_year, start_date, end_date)
SELECT 'B', 2015 + LEVEL,
       ADD_MONTHS(DATE '2016-02-01', 12 * (LEVEL - 1)),
       ADD_MONTHS(DATE '2016-06-30', 12 * (LEVEL - 1))
FROM dual CONNECT BY LEVEL <= 10;

COMMIT;

-- ---------------------------------------------------------------------
-- 2. Simulated cooperatives and farmers
-- ---------------------------------------------------------------------
-- 3 cooperatives, in three different climate zones
INSERT INTO cooperative (coop_name, district_id)
SELECT 'Huye Maize Cooperative (simulated)', district_id FROM district_location WHERE district_name = 'Huye' UNION ALL
SELECT 'Musanze Potato Cooperative (simulated)', district_id FROM district_location WHERE district_name = 'Musanze' UNION ALL
SELECT 'Nyagatare Maize Cooperative (simulated)', district_id FROM district_location WHERE district_name = 'Nyagatare';

-- 10 farmers per cooperative = 30 farmers, all flagged as simulated by default
INSERT INTO farmer (full_name, phone, cooperative_id, district_id)
SELECT 'Simulated Farmer ' || LPAD(ROW_NUMBER() OVER (ORDER BY c.cooperative_id, g.n), 2, '0'),
       '0780' || LPAD(ROW_NUMBER() OVER (ORDER BY c.cooperative_id, g.n), 6, '0'),
       c.cooperative_id, c.district_id
FROM cooperative c
CROSS JOIN (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= 10) g;

-- ---------------------------------------------------------------------
-- 3. Simulated user accounts (one per role, plus rule test cases)
--    officer_farmer is also Farmer 30 (rule 5: no decision on own policy)
--    farmer03 is in another cooperative than farmer01/02 (scoping rule)
--    farmer04 is inactive (inactive users are blocked)
-- ---------------------------------------------------------------------
INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('admin1', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='ADMIN'), NULL, NULL, 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('underwriter1', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='UNDERWRITER'), NULL, NULL, 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('manager_huye', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='MANAGER'), NULL,
        (SELECT cooperative_id FROM cooperative WHERE coop_name LIKE 'Huye%'), 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('manager_musanze', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='MANAGER'), NULL,
        (SELECT cooperative_id FROM cooperative WHERE coop_name LIKE 'Musanze%'), 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('manager_nyagatare', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='MANAGER'), NULL,
        (SELECT cooperative_id FROM cooperative WHERE coop_name LIKE 'Nyagatare%'), 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('officer1', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='CLAIMS_OFFICER'), NULL, NULL, 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('officer_farmer', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='CLAIMS_OFFICER'),
        (SELECT farmer_id FROM farmer WHERE full_name='Simulated Farmer 30'), NULL, 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('farmer01', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='FARMER'),
        (SELECT farmer_id FROM farmer WHERE full_name='Simulated Farmer 01'), NULL, 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('farmer02', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='FARMER'),
        (SELECT farmer_id FROM farmer WHERE full_name='Simulated Farmer 02'), NULL, 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('farmer03', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='FARMER'),
        (SELECT farmer_id FROM farmer WHERE full_name='Simulated Farmer 11'), NULL, 'Y');

INSERT INTO user_account (username, password_hash, role_id, farmer_id, cooperative_id, is_active)
VALUES ('farmer04', LOWER(RAWTOHEX(STANDARD_HASH('Demo#2026','SHA256'))),
        (SELECT role_id FROM role WHERE role_name='FARMER'),
        (SELECT farmer_id FROM farmer WHERE full_name='Simulated Farmer 03'), NULL, 'N');

COMMIT;

-- ---------------------------------------------------------------------
-- 4. Products (one per district) and season terms
--    Trigger = about the 25th percentile of the district's season rainfall
--    2016-2025, exit = about the 10th percentile (see report section 3).
-- ---------------------------------------------------------------------
INSERT INTO product (product_name, created_by)
SELECT 'Huye Rainfall Cover (simulated)', user_id FROM user_account WHERE username = 'underwriter1' UNION ALL
SELECT 'Musanze Rainfall Cover (simulated)', user_id FROM user_account WHERE username = 'underwriter1' UNION ALL
SELECT 'Nyagatare Rainfall Cover (simulated)', user_id FROM user_account WHERE username = 'underwriter1';

INSERT INTO product_term (product_id, season_id, trigger_mm, exit_mm, max_sum_insured, payout_cap_pct)
SELECT p.product_id, s.season_id, t.trig, t.ex, 300000, 100
FROM product p
JOIN (SELECT 'Huye' dn, 'A' sc, 476 trig, 423 ex FROM dual UNION ALL
      SELECT 'Huye',      'B', 419, 384 FROM dual UNION ALL
      SELECT 'Musanze',   'A', 413, 372 FROM dual UNION ALL
      SELECT 'Musanze',   'B', 370, 353 FROM dual UNION ALL
      SELECT 'Nyagatare', 'A', 340, 282 FROM dual UNION ALL
      SELECT 'Nyagatare', 'B', 249, 229 FROM dual) t
  ON p.product_name LIKE t.dn || '%'
JOIN season s ON s.season_code = t.sc;

COMMIT;

-- ---------------------------------------------------------------------
-- 5. Simulated policies: 30 farmers x 19 seasons = 570 policies,
--    each bought 14 days before its season starts (rule 1).
-- ---------------------------------------------------------------------
INSERT INTO policy (farmer_id, crop_id, term_id, season_id, district_id, sum_insured, purchase_date)
SELECT f.farmer_id, c.crop_id, pt.term_id, s.season_id, f.district_id,
       100000 + MOD(f.farmer_id, 3) * 100000,
       s.start_date - 14
FROM farmer f
JOIN district_location d ON d.district_id = f.district_id
JOIN product p ON p.product_name LIKE d.district_name || '%'
CROSS JOIN season s
JOIN product_term pt ON pt.product_id = p.product_id AND pt.season_id = s.season_id
JOIN crop c ON c.crop_name = CASE d.district_name WHEN 'Musanze' THEN 'Irish potato' ELSE 'Maize' END;

COMMIT;

-- ---------------------------------------------------------------------
-- 6. Check: expect 5 roles, 5 crops, 19 seasons, 3 coops, 30 farmers,
--    11 users, 3 products, 57 terms, 570 policies
-- ---------------------------------------------------------------------
SELECT (SELECT COUNT(*) FROM role)         AS roles,
       (SELECT COUNT(*) FROM crop)         AS crops,
       (SELECT COUNT(*) FROM season)       AS seasons,
       (SELECT COUNT(*) FROM cooperative)  AS coops,
       (SELECT COUNT(*) FROM farmer)       AS farmers,
       (SELECT COUNT(*) FROM user_account) AS users,
       (SELECT COUNT(*) FROM product)      AS products,
       (SELECT COUNT(*) FROM product_term) AS terms,
       (SELECT COUNT(*) FROM policy)       AS policies
FROM dual;
