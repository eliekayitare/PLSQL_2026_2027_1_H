-- =====================================================================
-- 08_question_views_and_ai_reader.sql
-- Answers to the 5 proposal questions (Q6 = my_watchlist in food_safety_pkg)
-- and the read-only access used by the "ask your system" notebook.
-- Part A and C run as FOOD_ADMIN. Part B runs as SYSTEM (local XE).
-- =====================================================================

-- ---------- PART A: views (FOOD_ADMIN) -------------------------------
-- Q1: categories with the highest average sugar (at least 20 products)
CREATE OR REPLACE VIEW v_q1_category_sugar AS
SELECT c.category_name, COUNT(*) AS products, ROUND(AVG(n.sugar_g),1) AS avg_sugar
FROM categories c
JOIN product_categories pc ON pc.category_id = c.category_id
JOIN nutrition_values n ON n.product_id = pc.product_id
GROUP BY c.category_name
HAVING COUNT(*) >= 20;

-- Q2: brands with the most products flagged for high salt
CREATE OR REPLACE VIEW v_q2_brand_salt AS
SELECT b.brand_name, COUNT(*) AS salt_alerts
FROM alerts a
JOIN products p ON p.product_id = a.product_id
JOIN brands b ON b.brand_id = p.brand_id
WHERE a.alert_type = 'SALT'
GROUP BY b.brand_name;

-- Q3: most common additives
CREATE OR REPLACE VIEW v_q3_additives AS
SELECT a.e_code, a.additive_name, COUNT(*) AS products
FROM additives a JOIN product_additives pa ON pa.additive_id = a.additive_id
GROUP BY a.e_code, a.additive_name;

-- Q4: countries selling the most high-sugar products
CREATE OR REPLACE VIEW v_q4_country_sugar AS
SELECT co.country_name, COUNT(*) AS high_sugar_products
FROM alerts a
JOIN product_countries pc ON pc.product_id = a.product_id
JOIN countries co ON co.country_id = pc.country_id
WHERE a.alert_type = 'SUGAR'
GROUP BY co.country_name;

-- Q5: share of Nutri-Score A products by year (graded products only)
CREATE OR REPLACE VIEW v_q5_nutriscore_year AS
SELECT EXTRACT(YEAR FROM p.added_date) AS yr,
       COUNT(*) AS graded,
       SUM(CASE WHEN n.grade = 'A' THEN 1 ELSE 0 END) AS grade_a,
       ROUND(100 * SUM(CASE WHEN n.grade = 'A' THEN 1 ELSE 0 END) / COUNT(*), 1) AS share_a
FROM products p JOIN nutrition_values n ON n.product_id = p.product_id
WHERE n.grade IS NOT NULL AND p.added_date IS NOT NULL
GROUP BY EXTRACT(YEAR FROM p.added_date);

-- Extra view for the AI feature
CREATE OR REPLACE VIEW v_alert_summary AS
SELECT alert_type, status, COUNT(*) AS alerts
FROM alerts GROUP BY alert_type, status;

-- ---------- PART B: read-only user (run as SYSTEM on local XE) -------
-- ALTER SESSION SET CONTAINER = XEPDB1;
-- CREATE USER food_reader IDENTIFIED BY read123;
-- GRANT CREATE SESSION TO food_reader;

-- ---------- PART C: grants on the views ONLY (FOOD_ADMIN) ------------
-- The AI user can SELECT these 7 views and nothing else (cannot change data).
GRANT SELECT ON v_q1_category_sugar   TO food_reader;
GRANT SELECT ON v_q2_brand_salt       TO food_reader;
GRANT SELECT ON v_q3_additives        TO food_reader;
GRANT SELECT ON v_q4_country_sugar    TO food_reader;
GRANT SELECT ON v_q5_nutriscore_year  TO food_reader;
GRANT SELECT ON v_prediction_chart    TO food_reader;
GRANT SELECT ON v_alert_summary       TO food_reader;

-- Proof for the demo:
-- SELECT table_name, privilege FROM user_tab_privs_made WHERE grantee = 'FOOD_READER';