
-- Q1. Which districts and seasons are riskiest? (variability of season rainfall, all 30 districts)
CREATE OR REPLACE VIEW v_ai_district_risk AS
SELECT d.district_name AS district, s.season_code AS season,
       ROUND(AVG(t.total))                  AS avg_season_rain_mm,
       ROUND(STDDEV(t.total))               AS stddev_mm,
       ROUND(STDDEV(t.total)/AVG(t.total)*100, 1) AS variability_pct
FROM (SELECT r.district_id, s.season_id, SUM(r.rain_mm) AS total
        FROM season s JOIN rainfall_daily r ON r.obs_date BETWEEN s.start_date AND s.end_date
       WHERE s.season_year <= 2025
       GROUP BY r.district_id, s.season_id) t
JOIN season s ON s.season_id = t.season_id
JOIN district_location d ON d.district_id = t.district_id
GROUP BY d.district_name, s.season_code;


-- Q2. Payouts by cooperative and season type (simulated policies)
CREATE OR REPLACE VIEW v_ai_payouts AS
 SELECT co.coop_name AS cooperative, s.season_code AS season,
       COUNT(*) AS claim_count, SUM(c.payout_amount) AS total_payout_rwf
FROM claim c
JOIN policy p ON p.policy_id = c.policy_id
JOIN season s ON s.season_id = p.season_id
JOIN farmer f ON f.farmer_id = p.farmer_id
JOIN cooperative co ON co.cooperative_id = f.cooperative_id
GROUP BY co.coop_name, s.season_code;


-- Q3. Which payout cap keeps total payouts within a budget? (cap scenarios)
CREATE OR REPLACE VIEW v_ai_cap_scenarios AS
 SELECT cap_pct,
       ROUND(SUM(calc_payout(sum_insured, trigger_mm, exit_mm, season_rainfall_mm, cap_pct))) AS total_payout_rwf,
       ROUND(SUM(sum_insured)) AS total_cover_rwf
FROM v_policy_season_rainfall
CROSS JOIN (SELECT 40 AS cap_pct FROM dual UNION ALL SELECT 60 FROM dual
            UNION ALL SELECT 80 FROM dual UNION ALL SELECT 100 FROM dual)
GROUP BY cap_pct;


-- Q4. Payout per year (shows bad years)
CREATE OR REPLACE VIEW v_ai_payouts_by_year AS 
SELECT EXTRACT(YEAR FROM s.end_date) AS payout_year,
       COUNT(*) AS claim_count, SUM(c.payout_amount) AS total_payout_rwf
FROM claim c JOIN policy p ON p.policy_id = c.policy_id
JOIN season s ON s.season_id = p.season_id
GROUP BY EXTRACT(YEAR FROM s.end_date);


-- Q5. Prediction: linear trend of Season B rainfall, predicted for 2027, against the 2027 trigger
 CREATE OR REPLACE VIEW v_ai_prediction AS
SELECT q.*,
       CASE
         WHEN q.predicted_2027_mm < q.trigger_2027_mm THEN 'BELOW TRIGGER - PAYOUT LIKELY'
         WHEN q.predicted_2027_mm < q.trigger_2027_mm * 1.1 THEN 'CLOSE TO TRIGGER - WATCH'
         ELSE 'ABOVE TRIGGER - NO PAYOUT EXPECTED'
       END AS expected_result
FROM (SELECT d.district_name,
       ROUND(REGR_SLOPE(t.total, s.season_year), 1)                       AS mm_change_per_year,
       ROUND(REGR_INTERCEPT(t.total, s.season_year) + REGR_SLOPE(t.total, s.season_year) * 2027) AS predicted_2027_mm,
       (SELECT pt.trigger_mm FROM product_term pt JOIN product pr ON pr.product_id = pt.product_id
          JOIN season s2 ON s2.season_id = pt.season_id
         WHERE pr.product_name LIKE d.district_name || '%' AND s2.season_code = 'B' AND s2.season_year = 2027) AS trigger_2027_mm
FROM (SELECT r.district_id, s.season_id, SUM(r.rain_mm) AS total
        FROM season s JOIN rainfall_daily r ON r.obs_date BETWEEN s.start_date AND s.end_date
       WHERE s.season_code = 'B' AND s.season_year <= 2025
       GROUP BY r.district_id, s.season_id) t
JOIN season s ON s.season_id = t.season_id
JOIN district_location d ON d.district_id = t.district_id
WHERE d.district_name IN ('Huye','Musanze','Nyagatare')
GROUP BY d.district_name) q; 

