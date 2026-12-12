-- 12_prediction_compare.sql
-- Back-test: predict Season B 2025 from 2016-2024 with two methods,
-- then compare each prediction with the real 2025 rainfall.
CREATE OR REPLACE VIEW v_prediction_compare AS
SELECT h.district_name,
       ROUND(h.trend_2025)                         AS trend_pred_mm,
       ROUND(h.avg_2016_2024)                      AS average_pred_mm,
       ROUND(a.actual_2025)                        AS actual_2025_mm,
       ROUND(ABS(h.trend_2025    - a.actual_2025)) AS trend_error_mm,
       ROUND(ABS(h.avg_2016_2024 - a.actual_2025)) AS average_error_mm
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
GROUP BY d.district_name
ORDER BY d.district_name;
) h

JOIN (      -- h: history 2016-2024, one row per district, with the two methods
      SELECT d.district_name,
             -- Method 1: straight-line trend, projected to 2025
             REGR_INTERCEPT(t.total, s.season_year)
               + REGR_SLOPE(t.total, s.season_year) * 2025   AS trend_2027,
             -- Method 2: plain average of the past seasons
             AVG(t.total)                                    AS avg_2016_2024
      FROM (SELECT r.district_id, s.season_id, SUM(r.rain_mm) AS total
              FROM season s JOIN rainfall_daily r ON r.obs_date BETWEEN s.start_date AND s.end_date
             WHERE s.season_code = 'B' AND s.season_year <= 2024
             GROUP BY r.district_id, s.season_id) t
      JOIN season s ON s.season_id = t.season_id
      JOIN district_location d ON d.district_id = t.district_id
      GROUP BY d.district_name
     ) h
JOIN (