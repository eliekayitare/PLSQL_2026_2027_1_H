
CREATE OR REPLACE VIEW v_ai_agency_summary AS
SELECT x.agency_name, x.total_requests, x.open_requests, x.closed_requests,
       q3.avg_hours AS avg_resolution_hours, q3.median_hours AS median_resolution_hours,
       RANK() OVER (ORDER BY x.total_requests DESC) AS rank_most_requests,
       RANK() OVER (ORDER BY q3.median_hours DESC NULLS LAST) AS rank_longest_median_resolution
FROM (SELECT a.agency_name, COUNT(*) AS total_requests,
             SUM(CASE WHEN s.status_name = 'Open' THEN 1 ELSE 0 END) AS open_requests,
             SUM(CASE WHEN s.status_name = 'Closed' THEN 1 ELSE 0 END) AS closed_requests
      FROM v_base_requests r
      JOIN agencies a ON a.agency_id = r.agency_id
      JOIN request_statuses s ON s.status_id = r.status_id
      GROUP BY a.agency_name) x
LEFT JOIN v_q3_resolution_by_agency q3 ON q3.agency_name = x.agency_name;

CREATE OR REPLACE VIEW v_ai_type_summary AS
SELECT t.service_name, t.is_information, COUNT(*) AS total_requests,
       RANK() OVER (ORDER BY COUNT(*) DESC) AS rank_most_requests
FROM v_base_requests r JOIN service_types t ON t.service_type_id = r.service_type_id
GROUP BY t.service_name, t.is_information;

CREATE OR REPLACE VIEW v_ai_monthly AS
SELECT TO_CHAR(month_start, 'YYYY-MM') AS month, total_requests,
       RANK() OVER (ORDER BY total_requests DESC) AS rank_busiest_month,
       RANK() OVER (ORDER BY total_requests ASC)  AS rank_quietest_month
FROM v_q5_monthly_trend;

CREATE OR REPLACE VIEW v_ai_predictions AS
SELECT a.agency_name, t.service_name, p.method, p.predicted_hours,
       ROUND(p.predicted_hours / 24, 1) AS predicted_days, m.n AS past_cases
FROM predictions p
JOIN prediction_eval e ON e.method = p.method AND e.is_selected = 'Y'
JOIN agencies a ON a.agency_id = p.agency_id
JOIN service_types t ON t.service_type_id = p.service_type_id
LEFT JOIN v_pred_models m ON m.agency_id = p.agency_id AND m.service_type_id = p.service_type_id
ORDER BY m.n DESC NULLS LAST
FETCH FIRST 50 ROWS ONLY;

GRANT SELECT ON v_ai_agency_summary TO ai_reader;
GRANT SELECT ON v_ai_type_summary   TO ai_reader;
GRANT SELECT ON v_ai_monthly        TO ai_reader;
GRANT SELECT ON v_ai_predictions    TO ai_reader;



