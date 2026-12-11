
CREATE OR REPLACE VIEW v_base_requests AS
SELECT * FROM service_requests WHERE request_id < 90000000;

CREATE OR REPLACE VIEW v_resolution_clean AS
SELECT r.* FROM v_resolution_data r
WHERE r.request_id < 90000000 AND r.resolution_hours <= 9924.5;  -- excludes the top 1 percent

CREATE OR REPLACE VIEW v_q1_requests_by_agency AS
SELECT a.agency_name, COUNT(*) total_requests,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) pct_of_all
FROM v_base_requests r JOIN agencies a ON a.agency_id = r.agency_id
GROUP BY a.agency_name;

CREATE OR REPLACE VIEW v_q2_requests_by_type AS
SELECT t.service_name, COUNT(*) total_requests,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) pct_of_all
FROM v_base_requests r JOIN service_types t ON t.service_type_id = r.service_type_id
GROUP BY t.service_name;

CREATE OR REPLACE VIEW v_q3_resolution_by_agency AS
SELECT a.agency_name, COUNT(*) closed_requests,
       ROUND(AVG(v.resolution_hours), 1) avg_hours,
       ROUND(MEDIAN(v.resolution_hours), 1) median_hours
FROM v_resolution_clean v JOIN agencies a ON a.agency_id = v.agency_id
GROUP BY a.agency_name;

CREATE OR REPLACE VIEW v_q4_open_vs_closed AS
SELECT s.status_name, COUNT(*) total_requests,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) pct_of_all
FROM v_base_requests r JOIN request_statuses s ON s.status_id = r.status_id
GROUP BY s.status_name;

CREATE OR REPLACE VIEW v_q5_monthly_trend AS
SELECT TRUNC(requested_at, 'MM') month_start, COUNT(*) total_requests
FROM v_base_requests GROUP BY TRUNC(requested_at, 'MM');




SELECT * FROM v_q1_requests_by_agency ORDER BY total_requests DESC FETCH FIRST 10 ROWS ONLY;
SELECT * FROM v_q2_requests_by_type ORDER BY total_requests DESC FETCH FIRST 10 ROWS ONLY;
SELECT * FROM v_q3_resolution_by_agency WHERE closed_requests >= 100 ORDER BY avg_hours DESC;
SELECT * FROM v_q4_open_vs_closed;
SELECT * FROM v_q5_monthly_trend ORDER BY month_start;