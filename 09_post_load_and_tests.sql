-- =====================================================================
-- 09_post_load_and_tests.sql
-- Steps to run AFTER every data_load_pkg.run_all, then the demo tests.
-- Run as FOOD_ADMIN.
-- =====================================================================

-- ---------- A. After the load -----------------------------------------
-- 1. Flag products sold in Rwanda
UPDATE products SET sold_in_rwanda = 'Y'
WHERE product_id IN (
  SELECT pc.product_id FROM product_countries pc
  JOIN countries c ON c.country_id = pc.country_id
  WHERE c.country_name = 'Rwanda');

-- 2. Additive alerts (one open alert per product with a flagged additive).
--    Nutrient alerts are NOT inserted here: trg_nutrition_alerts already
--    created them while the products were loaded.
INSERT INTO alerts (product_id, alert_type, message)
SELECT pa.product_id, 'ADDITIVE',
       'Contains flagged additive ' || MIN(a.e_code)
FROM product_additives pa JOIN additives a ON a.additive_id = pa.additive_id
WHERE a.is_flagged = 'Y'
GROUP BY pa.product_id;

COMMIT;

-- 3. Refresh the prediction (admin only)
-- SET SERVEROUTPUT ON
-- BEGIN run_prediction_secure('admin1'); END;
-- /

-- ---------- B. Checks --------------------------------------------------
-- SELECT COUNT(*) FROM products;            -- expected 16841
-- SELECT COUNT(*) FROM rejected_rows;       -- expected 33832  (sum = 50673)
-- SELECT alert_type, COUNT(*) FROM alerts GROUP BY alert_type;
-- SELECT is_local, sold_in_rwanda, COUNT(*) FROM products GROUP BY is_local, sold_in_rwanda;

-- ---------- C. Demo test block (rules 1, 4, 5, 6 and the innovation) ---
-- Replace PUT_BARCODE_HERE with: SELECT barcode FROM products WHERE ROWNUM = 1;
-- Replace the alert id with:     SELECT MIN(alert_id) FROM alerts WHERE status = 'OPEN';
/*
SET SERVEROUTPUT ON
BEGIN
  food_safety_pkg.search_product('consumer1', 'PUT_BARCODE_HERE');        -- works
  food_safety_pkg.change_limit('consumer1', 'SUGAR', 20);                 -- role not allowed
  food_safety_pkg.change_limit('nutri1', 'SUGAR', 150);                   -- rule 1: invalid value
  food_safety_pkg.close_alert('inspector1', 1, NULL);                     -- rule 4: note required
  food_safety_pkg.close_alert('inspector1', 1, 'Checked and verified');   -- works
  food_safety_pkg.set_user_active('admin1', 'consumer1', 'N');            -- deactivate
  food_safety_pkg.search_product('consumer1', 'PUT_BARCODE_HERE');        -- rule 6: inactive
  food_safety_pkg.set_user_active('admin1', 'consumer1', 'Y');            -- reactivate
  food_safety_pkg.advice('consumer1', 'PUT_BARCODE_HERE');                -- health-profile advice
  staff_pkg.add_inspection_note('inspector1', 'PUT_BARCODE_HERE', 'Label does not match values');
  staff_pkg.view_audit('admin1', 8);
  run_prediction_secure('consumer1');                                      -- blocked
  prediction_pkg.show_forecast('nutri1');
END;
/
*/

-- Innovation demo: same product, different advice by health profile
-- UPDATE users SET health_profile = 'DIABETES' WHERE username = 'consumer1'; COMMIT;
-- BEGIN food_safety_pkg.advice('consumer1', 'PUT_BARCODE_HERE'); END; /
-- UPDATE users SET health_profile = 'HEALTHY'  WHERE username = 'consumer1'; COMMIT;

-- Trigger test (rule 2): raise sugar of a low-sugar product, check alert, undo
-- UPDATE nutrition_values SET sugar_g = 60 WHERE product_id = <id>;
-- SELECT alert_type, status, message FROM alerts WHERE product_id = <id>;
-- ROLLBACK;

-- Rejected-row evidence
-- SELECT reason, COUNT(*) FROM rejected_rows GROUP BY reason ORDER BY 2 DESC;