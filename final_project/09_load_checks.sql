

SELECT reject_reason, COUNT(*) FROM rejected_records GROUP BY reject_reason;

SELECT COUNT(*) FROM service_requests;

SELECT s.status_name, COUNT(*) total
FROM service_requests r JOIN request_statuses s ON s.status_id = r.status_id
GROUP BY s.status_name;

SELECT * FROM load_runs;


SELECT ROUND(MIN(resolution_hours),1) min_h, ROUND(MEDIAN(resolution_hours),1) median_h,
       ROUND(AVG(resolution_hours),1) avg_h, ROUND(MAX(resolution_hours),1) max_h,
       SUM(CASE WHEN resolution_hours = 0 THEN 1 ELSE 0 END) zero_hours,
       SUM(CASE WHEN resolution_hours > 4380 THEN 1 ELSE 0 END) over_6_months
FROM service_requests WHERE resolution_hours IS NOT NULL;


-- A. Which request types close instantly?
SELECT t.service_name, COUNT(*) zero_hour_requests
FROM service_requests r JOIN service_types t ON t.service_type_id = r.service_type_id
WHERE r.resolution_hours = 0
GROUP BY t.service_name ORDER BY 2 DESC FETCH FIRST 10 ROWS ONLY;

-- B. What do their notes say?
SELECT NVL(status_notes,'(blank)') notes, COUNT(*) n
FROM service_requests WHERE resolution_hours = 0
GROUP BY status_notes ORDER BY 2 DESC FETCH FIRST 5 ROWS ONLY;

-- C. How long do the non-instant requests take?
SELECT ROUND(PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY resolution_hours),1) p50,
       ROUND(PERCENTILE_CONT(0.9)  WITHIN GROUP (ORDER BY resolution_hours),1) p90,
       ROUND(PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY resolution_hours),1) p95,
       ROUND(PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY resolution_hours),1) p99
FROM service_requests WHERE resolution_hours > 0;

SELECT COUNT(*) coords_outside_philadelphia
FROM service_requests
WHERE lat IS NOT NULL AND (lat NOT BETWEEN 39.8 AND 40.2 OR lon NOT BETWEEN -75.4 AND -74.9);