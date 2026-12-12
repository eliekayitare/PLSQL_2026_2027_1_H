-- =====================================================================
-- 10_eda.sql  - Exploratory data analysis in SQL (course deck, module 3)
--   A. validation counts   (deck slide 9)
--   B. size, mean, median, spread of the key columns   (slide 10)
--   C. groups, years and delays   (slide 11)
--   D. correlation and REGRESSION LINES   (slide 11)
--   E. a view for the Python models, and its grant
-- "Expected" values were calculated from the raw file with the same
-- cleaning rules. Your Oracle numbers should match them or be very close.
-- =====================================================================

-- ---------------------------------------------------------------------
-- A. VALIDATION ON THE STAGING TABLE (what the cleaning had to handle)
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS staged_rows FROM stg_shipments;                         -- 10324
SELECT COUNT(*) - COUNT(shipment_mode) AS missing_mode FROM stg_shipments;   -- 360
SELECT COUNT(*) AS impossible_price
  FROM stg_shipments WHERE pkg_data_clean.to_num(unit_price) <= 0;          -- 103
SELECT COUNT(*) AS rows_in_suspected_duplicate_groups FROM (
  SELECT po_so_no, asn_dn_no, item_description, line_item_quantity, unit_price,
         scheduled_delivery_date, COUNT(*) AS n
    FROM stg_shipments
   GROUP BY po_so_no, asn_dn_no, item_description, line_item_quantity, unit_price,
            scheduled_delivery_date
  HAVING COUNT(*) > 1);

-- ---------------------------------------------------------------------
-- B. SIZE, MEAN, MEDIAN AND SPREAD OF THE CLEAN DATA
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS clean_rows FROM shipments;                               -- 10217

-- Expected: unit_price mean 0.618, median 0.16, std 3.292, min 0.01, max 238.65
SELECT 'unit_price' AS measure, COUNT(unit_price) AS n,
       ROUND(AVG(unit_price), 3)    AS mean_value,
       ROUND(MEDIAN(unit_price), 3) AS median_value,
       ROUND(STDDEV(unit_price), 3) AS std_dev,
       MIN(unit_price) AS min_value, MAX(unit_price) AS max_value
  FROM shipments
UNION ALL
SELECT 'quantity', COUNT(quantity), ROUND(AVG(quantity), 1), ROUND(MEDIAN(quantity), 1),
       ROUND(STDDEV(quantity), 1), MIN(quantity), MAX(quantity)
  FROM shipments
UNION ALL
SELECT 'freight_cost_usd', COUNT(freight_cost_usd), ROUND(AVG(freight_cost_usd), 1),
       ROUND(MEDIAN(freight_cost_usd), 1), ROUND(STDDEV(freight_cost_usd), 1),
       MIN(freight_cost_usd), MAX(freight_cost_usd)
  FROM shipments
UNION ALL
SELECT 'weight_kg', COUNT(weight_kg), ROUND(AVG(weight_kg), 1), ROUND(MEDIAN(weight_kg), 1),
       ROUND(STDDEV(weight_kg), 1), MIN(weight_kg), MAX(weight_kg)
  FROM shipments
UNION ALL
SELECT 'delay_days', COUNT(delay_days), ROUND(AVG(delay_days), 2), ROUND(MEDIAN(delay_days), 2),
       ROUND(STDDEV(delay_days), 2), MIN(delay_days), MAX(delay_days)
  FROM shipments;
-- Read it: for unit_price the mean (0.618) is almost 4 times the median (0.16).
-- A few very expensive test kits pull the mean up, so the median is the
-- better "typical price". n shows how many values are not missing.

-- ---------------------------------------------------------------------
-- C. CATEGORY AGAINST NUMBER, OVER TIME, AND DELAYS
-- ---------------------------------------------------------------------
-- Price by product group.  Expected ARV mean 0.217 median 0.14 (8516 rows);
-- HRDT mean 2.689 median 0.89 (1655 rows)
SELECT p.group_code, COUNT(*) AS n,
       ROUND(AVG(s.unit_price), 3)    AS mean_price,
       ROUND(MEDIAN(s.unit_price), 3) AS median_price,
       ROUND(STDDEV(s.unit_price), 3) AS std_dev
  FROM shipments s JOIN products p ON p.product_id = s.product_id
 GROUP BY p.group_code ORDER BY n DESC;

-- Price over time, mean and median per year
SELECT p.group_code, EXTRACT(YEAR FROM s.scheduled_date) AS yr, COUNT(*) AS n,
       ROUND(AVG(s.unit_price), 3) AS mean_price, ROUND(MEDIAN(s.unit_price), 3) AS median_price
  FROM shipments s JOIN products p ON p.product_id = s.product_id
 WHERE p.group_code IN ('ARV', 'HRDT')
 GROUP BY p.group_code, EXTRACT(YEAR FROM s.scheduled_date)
 ORDER BY p.group_code, yr;


SELECT COUNT(*) AS delivered,
       SUM(CASE WHEN status = 'DELAYED' THEN 1 ELSE 0 END) AS delayed,
       ROUND(100 * SUM(CASE WHEN status = 'DELAYED' THEN 1 ELSE 0 END) / COUNT(*), 1) AS delayed_pct,
       ROUND(AVG(delay_days), 2) AS mean_delay_days,
       ROUND(MEDIAN(delay_days), 1) AS median_delay_days,
       ROUND(AVG(CASE WHEN status = 'DELAYED' THEN delay_days END), 1) AS mean_delay_of_late_ones
  FROM shipments WHERE delivered_date IS NOT NULL;


SELECT NVL(shipment_mode, '(missing)') AS ship_mode, COUNT(*) AS n,
       ROUND(AVG(delay_days), 2) AS mean_delay_days
  FROM shipments WHERE delivered_date IS NOT NULL
 GROUP BY shipment_mode ORDER BY mean_delay_days DESC;

-- ---------------------------------------------------------------------
-- D. CORRELATION AND REGRESSION LINES
-- ---------------------------------------------------------------------
-- Correlation runs from -1 to 1. Expected: price vs quantity -0.053,
-- freight vs weight +0.232 (the only noticeable one)
SELECT ROUND(CORR(unit_price, quantity), 3)        AS price_vs_quantity,
       ROUND(CORR(freight_cost_usd, weight_kg), 3) AS freight_vs_weight
  FROM shipments;

-- REGRESSION LINE of the yearly average price on the year:  price = intercept + slope * year
-- Expected:  ARV  slope -0.0018, intercept 3.78,    R2 0.027
--            HRDT slope +0.0754, intercept -149.06, R2 0.083
SELECT group_code, COUNT(*) AS years,
       ROUND(REGR_SLOPE(avg_price, yr), 4)     AS slope,
       ROUND(REGR_INTERCEPT(avg_price, yr), 2) AS intercept,
       ROUND(REGR_R2(avg_price, yr), 3)        AS r_squared
  FROM v_yearly_prices
 WHERE group_code IN ('ARV', 'HRDT')
 GROUP BY group_code;
-- Read it: R2 is the share of the yearly changes that the straight line
-- explains. 0.027 and 0.083 mean almost nothing: the price does not follow a
-- clear trend over the years, so the regression line is a weak forecast.

-- Value of the line for a year, for example the predicted 2016 price:
SELECT group_code,
       ROUND(REGR_INTERCEPT(avg_price, yr) + REGR_SLOPE(avg_price, yr) * 2016, 4) AS line_at_2016
  FROM v_yearly_prices
 WHERE group_code IN ('ARV', 'HRDT')
 GROUP BY group_code;

-- Does price follow inflation? Row level, per group.
-- Expected: ARV corr 0.035, R2 0.0012 (8423 rows); HRDT corr 0.029, R2 0.0008 (1637 rows)
SELECT p.group_code, COUNT(*) AS n,
       ROUND(CORR(s.unit_price, i.inflation_pct), 3)      AS correlation,
       ROUND(REGR_SLOPE(s.unit_price, i.inflation_pct), 4) AS slope,
       ROUND(REGR_R2(s.unit_price, i.inflation_pct), 4)    AS r_squared
  FROM shipments s
  JOIN products p ON p.product_id = s.product_id
  JOIN inflation_rates i ON i.country_id = s.country_id
                        AND i.year = EXTRACT(YEAR FROM s.scheduled_date)
 WHERE p.group_code IN ('ARV', 'HRDT')
 GROUP BY p.group_code;

-- ---------------------------------------------------------------------
-- E. VIEW FOR THE PYTHON MODELS (notebook eda_and_models.ipynb)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_model_data AS
SELECT s.shipment_id,
       p.item_description,
       p.group_code,
       NVL(s.shipment_mode, 'Unknown')       AS shipment_mode,
       EXTRACT(YEAR FROM s.scheduled_date)   AS yr,
       s.quantity,
       s.unit_price,
       s.freight_cost_usd,
       s.weight_kg,
       s.delay_days,
       i.inflation_pct
  FROM shipments s
  JOIN products p ON p.product_id = s.product_id
  LEFT JOIN inflation_rates i ON i.country_id = s.country_id
                             AND i.year = EXTRACT(YEAR FROM s.scheduled_date);

GRANT SELECT ON v_model_data TO pharma_ai;

SELECT COUNT(*) AS model_rows, ROUND(100 * COUNT(inflation_pct) / COUNT(*), 1) AS pct_with_inflation
  FROM v_model_data;                                                        
