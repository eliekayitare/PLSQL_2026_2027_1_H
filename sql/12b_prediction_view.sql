-- 12b_prediction_view.sql
-- Run as CROPINS after 10_ai_views.sql and 12_prediction_compare.sql.
-- Replaces v_ai_prediction (first created in 10_ai_views.sql).
-- The back-test in 12_prediction_compare.sql showed the 2016-2025 AVERAGE was more
-- accurate than the straight-line TREND (129 mm vs 141 mm average error over 30 districts),
-- so the expected result now uses the average; the trend is kept as a second opinion.
CREATE OR REPLACE VIEW v_ai_prediction AS
SELECT q.*,
       CASE
         WHEN q.avg_pred_2027_mm < q.trigger_2027_mm       THEN 'BELOW TRIGGER - PAYOUT LIKELY'
         WHEN q.avg_pred_2027_mm < q.trigger_2027_mm * 1.1 THEN 'CLOSE TO TRIGGER - WATCH'
         ELSE 'ABOVE TRIGGER - NO PAYOUT EXPECTED'
       END AS expected_result
FROM (SELECT d.district_name,
             ROUND(AVG(t.total))                               AS avg_pred_2027_mm,
             ROUND(REGR_INTERCEPT(t.total, s.season_year)
                   + REGR_SLOPE(t.total, s.season_year) * 2027) AS trend_pred_2027_mm,
             ROUND(REGR_SLOPE(t.total, s.season_year), 1)       AS trend_mm_per_year,
             (SELECT pt.trigger_mm FROM product_term pt JOIN product pr ON pr.product_id = pt.product_id
                JOIN season s2 ON s2.season_id = pt.season_id
               WHERE pr.product_name LIKE d.district_name || '%'
                 AND s2.season_code = 'B' AND s2.season_year = 2027) AS trigger_2027_mm
      FROM (SELECT r.district_id, s.season_id, SUM(r.rain_mm) AS total
              FROM season s JOIN rainfall_daily r ON r.obs_date BETWEEN s.start_date AND s.end_date
             WHERE s.season_code = 'B' AND s.season_year <= 2025
             GROUP BY r.district_id, s.season_id) t
      JOIN season s ON s.season_id = t.season_id
      JOIN district_location d ON d.district_id = t.district_id
      WHERE d.district_name IN ('Huye','Musanze','Nyagatare')
      GROUP BY d.district_name) q;

SELECT * FROM v_ai_prediction;