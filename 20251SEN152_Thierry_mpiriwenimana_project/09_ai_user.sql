-- =====================================================================
-- 09_ai_user.sql  - read-only database user for the "Ask your system" AI
-- The AI notebook connects as PHARMA_AI. This user can log in and read
-- ONLY the views listed below. It cannot read the real tables and it
-- cannot change anything, so even a bad AI answer cannot damage the data.
-- =====================================================================

-- ---------------------------------------------------------------------
-- PART A: run as SYSTEM  (connection "system")
-- Replace CHANGE_ME with a password of your own. Never push it to GitHub.
-- ---------------------------------------------------------------------
ALTER SESSION SET CONTAINER = XEPDB1;

CREATE USER pharma_ai IDENTIFIED BY "CHANGE_ME";
GRANT CREATE SESSION TO pharma_ai;

-- ---------------------------------------------------------------------
-- PART B: run as PHARMA  (connection "Pharma_predictions")
-- ---------------------------------------------------------------------
GRANT SELECT ON v_shipment_details       TO pharma_ai;
GRANT SELECT ON v_yearly_prices          TO pharma_ai;
GRANT SELECT ON v_q1_price_growth        TO pharma_ai;
GRANT SELECT ON v_q2_vendor_delays       TO pharma_ai;
GRANT SELECT ON v_q3_forecast            TO pharma_ai;
GRANT SELECT ON v_q4_freight_by_country  TO pharma_ai;
GRANT SELECT ON v_q5_price_vs_inflation  TO pharma_ai;
GRANT SELECT ON v_forecast_compare       TO pharma_ai;

-- Check (as PHARMA): should list 8 rows
SELECT table_name, privilege FROM user_tab_privs_made
 WHERE grantee = 'PHARMA_AI' ORDER BY table_name;
