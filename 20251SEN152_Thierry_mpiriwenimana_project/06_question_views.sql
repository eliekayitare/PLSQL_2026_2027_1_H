-- =====================================================================

-- Views that answer the project questions. They only READ data, so they
-- are also the views the "Ask your system (AI)" part will use later.
--   Q1  Which medicines had the biggest price growth?
--   Q2  Which vendors have the most delays?
--   Q3  Which countries pay the most freight?
--   Q4  How do prices relate to inflation?
-- =====================================================================

-- A readable view of every shipment (names instead of ids)
CREATE OR REPLACE VIEW v_shipment_details AS
SELECT s.shipment_id,
       c.country_name,
       v.vendor_name,
       p.item_description,
       p.group_code,
       s.shipment_mode,
       s.scheduled_date,
       s.delivered_date,
       s.delay_days,
       s.status,
       s.quantity,
       s.unit_price,
       s.freight_cost_usd,
       s.quality_flag
  FROM shipments s
  JOIN countries c ON c.country_id = s.country_id
  JOIN vendors   v ON v.vendor_id  = s.vendor_id
  JOIN products  p ON p.product_id = s.product_id;

-- Average unit price per product group and year (also used by the forecast)
CREATE OR REPLACE VIEW v_yearly_prices AS
SELECT p.group_code,
       EXTRACT(YEAR FROM s.scheduled_date) AS yr,
       ROUND(AVG(s.unit_price), 4)         AS avg_price,
       COUNT(*)                            AS n_shipments
  FROM shipments s
  JOIN products p ON p.product_id = s.product_id
 GROUP BY p.group_code, EXTRACT(YEAR FROM s.scheduled_date);

-- Q1: price growth per medicine (first year against last year)
CREATE OR REPLACE VIEW v_q1_price_growth AS
WITH y AS (
  SELECT s.product_id,
         EXTRACT(YEAR FROM s.scheduled_date) AS yr,
         AVG(s.unit_price) AS avg_price,
         COUNT(*)          AS n
    FROM shipments s
   GROUP BY s.product_id, EXTRACT(YEAR FROM s.scheduled_date)
),
agg AS (
  SELECT product_id,
         MIN(yr)  AS first_year,
         MAX(yr)  AS last_year,
         COUNT(*) AS years_seen,
         SUM(n)   AS total_shipments,
         MAX(avg_price) KEEP (DENSE_RANK FIRST ORDER BY yr) AS first_price,
         MAX(avg_price) KEEP (DENSE_RANK LAST  ORDER BY yr) AS last_price
    FROM y
   GROUP BY product_id
)
SELECT p.item_description,
       p.group_code,
       a.first_year,
       a.last_year,
       ROUND(a.first_price, 4) AS first_price,
       ROUND(a.last_price, 4)  AS last_price,
       ROUND((a.last_price - a.first_price) / a.first_price * 100, 1) AS growth_pct,
       a.total_shipments
  FROM agg a
  JOIN products p ON p.product_id = a.product_id
 WHERE a.years_seen >= 3
   AND a.total_shipments >= 10
   AND a.first_price > 0;

-- Q2: delivery delays per vendor (only vendors with at least 20 deliveries)
CREATE OR REPLACE VIEW v_q2_vendor_delays AS
SELECT v.vendor_name,
       COUNT(*) AS delivered_shipments,
       ROUND(AVG(s.delay_days), 2) AS avg_delay_days,
       SUM(CASE WHEN s.status = 'DELAYED' THEN 1 ELSE 0 END) AS delayed_shipments,
       ROUND(100 * SUM(CASE WHEN s.status = 'DELAYED' THEN 1 ELSE 0 END) / COUNT(*), 1)
                                                            AS delay_rate_pct
  FROM shipments s
  JOIN vendors v ON v.vendor_id = s.vendor_id
 WHERE s.delivered_date IS NOT NULL
 GROUP BY v.vendor_name
HAVING COUNT(*) >= 20;

-- Q3: freight cost per country (only rows where freight is a real number)
CREATE OR REPLACE VIEW v_q3_freight_by_country AS
SELECT c.country_name,
       COUNT(*)                          AS shipments_with_freight,
       ROUND(SUM(s.freight_cost_usd), 0) AS total_freight_usd,
       ROUND(AVG(s.freight_cost_usd), 0) AS avg_freight_usd
  FROM shipments s
  JOIN countries c ON c.country_id = s.country_id
 WHERE s.freight_cost_usd IS NOT NULL
 GROUP BY c.country_name
HAVING COUNT(*) >= 20;

-- Q4: yearly average price next to the average inflation of the countries
--     that received the shipments that year
CREATE OR REPLACE VIEW v_q4_price_vs_inflation AS
SELECT p.group_code,
       EXTRACT(YEAR FROM s.scheduled_date) AS yr,
       ROUND(AVG(s.unit_price), 4)         AS avg_price,
       ROUND(AVG(i.inflation_pct), 2)      AS avg_inflation_pct,
       COUNT(*)                            AS n_shipments
  FROM shipments s
  JOIN products p ON p.product_id = s.product_id
  JOIN inflation_rates i
    ON i.country_id = s.country_id
   AND i.year = EXTRACT(YEAR FROM s.scheduled_date)
 GROUP BY p.group_code, EXTRACT(YEAR FROM s.scheduled_date);

SELECT view_name FROM user_views ORDER BY view_name;

-- =====================================================================
-- QUERIES THAT ANSWER THE QUESTIONS (run one by one; export for charts)
-- =====================================================================

-- Q1: top 5 medicines by price growth
SELECT * FROM v_q1_price_growth ORDER BY growth_pct DESC FETCH FIRST 5 ROWS ONLY;

-- Q2: vendors with the highest delay rate
SELECT * FROM v_q2_vendor_delays ORDER BY delay_rate_pct DESC FETCH FIRST 10 ROWS ONLY;

-- Q3: countries with the highest total freight
SELECT * FROM v_q3_freight_by_country ORDER BY total_freight_usd DESC FETCH FIRST 10 ROWS ONLY;

-- Q5: correlation between average price and inflation, per product group
SELECT group_code,
       ROUND(CORR(avg_price, avg_inflation_pct), 3) AS correlation,
       COUNT(*) AS years_compared
  FROM v_q5_price_vs_inflation
 GROUP BY group_code
HAVING COUNT(*) >= 5
 ORDER BY group_code;

-- Chart data: yearly price trend for the two big groups
SELECT yr, group_code, avg_price
  FROM v_yearly_prices
 WHERE group_code IN ('ARV', 'HRDT')
 ORDER BY group_code, yr;

-- Extra finding: delay by shipment mode
SELECT NVL(shipment_mode, '(missing)') AS ship_mode,
       COUNT(*) AS delivered,
       ROUND(AVG(delay_days), 2) AS avg_delay_days,
       ROUND(100 * SUM(CASE WHEN status = 'DELAYED' THEN 1 ELSE 0 END) / COUNT(*), 1) AS delay_rate_pct
  FROM shipments
 WHERE delivered_date IS NOT NULL
 GROUP BY shipment_mode
 ORDER BY delay_rate_pct DESC;
