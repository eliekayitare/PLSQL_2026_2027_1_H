-- Phase 3: reference data - 30 districts (approximate centres).
-- Names must match download_rainfall.py exactly. Run as your project user (CROPINS).
-- Uses INSERT ... SELECT ... UNION ALL because district_id is an identity column
-- (INSERT ALL gives every row the same identity value and fails with ORA-00001).
INSERT INTO district_location (district_name, province, latitude, longitude)
SELECT 'Gasabo','Kigali',-1.89,30.12 FROM dual UNION ALL
SELECT 'Kicukiro','Kigali',-1.98,30.10 FROM dual UNION ALL
SELECT 'Nyarugenge','Kigali',-1.96,30.05 FROM dual UNION ALL
SELECT 'Nyanza','Southern',-2.35,29.75 FROM dual UNION ALL
SELECT 'Gisagara','Southern',-2.60,29.85 FROM dual UNION ALL
SELECT 'Nyaruguru','Southern',-2.70,29.55 FROM dual UNION ALL
SELECT 'Huye','Southern',-2.60,29.74 FROM dual UNION ALL
SELECT 'Nyamagabe','Southern',-2.47,29.41 FROM dual UNION ALL
SELECT 'Ruhango','Southern',-2.23,29.78 FROM dual UNION ALL
SELECT 'Muhanga','Southern',-2.08,29.75 FROM dual UNION ALL
SELECT 'Kamonyi','Southern',-2.00,29.90 FROM dual UNION ALL
SELECT 'Karongi','Western',-2.17,29.35 FROM dual UNION ALL
SELECT 'Rutsiro','Western',-1.95,29.33 FROM dual UNION ALL
SELECT 'Rubavu','Western',-1.68,29.35 FROM dual UNION ALL
SELECT 'Nyabihu','Western',-1.65,29.50 FROM dual UNION ALL
SELECT 'Ngororero','Western',-1.87,29.62 FROM dual UNION ALL
SELECT 'Rusizi','Western',-2.48,28.90 FROM dual UNION ALL
SELECT 'Nyamasheke','Western',-2.35,29.10 FROM dual UNION ALL
SELECT 'Rulindo','Northern',-1.75,29.98 FROM dual UNION ALL
SELECT 'Gakenke','Northern',-1.69,29.78 FROM dual UNION ALL
SELECT 'Musanze','Northern',-1.50,29.63 FROM dual UNION ALL
SELECT 'Burera','Northern',-1.47,29.83 FROM dual UNION ALL
SELECT 'Gicumbi','Northern',-1.58,30.07 FROM dual UNION ALL
SELECT 'Rwamagana','Eastern',-1.95,30.43 FROM dual UNION ALL
SELECT 'Nyagatare','Eastern',-1.30,30.33 FROM dual UNION ALL
SELECT 'Gatsibo','Eastern',-1.58,30.40 FROM dual UNION ALL
SELECT 'Kayonza','Eastern',-1.88,30.65 FROM dual UNION ALL
SELECT 'Kirehe','Eastern',-2.27,30.70 FROM dual UNION ALL
SELECT 'Ngoma','Eastern',-2.15,30.50 FROM dual UNION ALL
SELECT 'Bugesera','Eastern',-2.20,30.15 FROM dual;

COMMIT;

SELECT COUNT(*) AS districts_loaded FROM district_location;  -- expect 30
