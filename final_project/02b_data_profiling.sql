-- 1. Size and variety
SELECT COUNT(*) total,
       COUNT(DISTINCT service_request_id) distinct_ids,
       COUNT(DISTINCT agency_responsible) agencies,
       COUNT(DISTINCT service_name) service_names,
       COUNT(DISTINCT service_type) service_types,
       COUNT(DISTINCT zipcode) zips
FROM stg_philly311_ext;

-- 2. Status values, and how many have a closed date
SELECT status, COUNT(*) total, COUNT(closed_datetime) with_closed_date
FROM stg_philly311_ext GROUP BY status;

-- 3. Missing values in key columns
SELECT SUM(CASE WHEN requested_datetime IS NULL THEN 1 ELSE 0 END) no_requested,
       SUM(CASE WHEN agency_responsible IS NULL THEN 1 ELSE 0 END) no_agency,
       SUM(CASE WHEN service_code IS NULL THEN 1 ELSE 0 END) no_service_code,
       SUM(CASE WHEN zipcode IS NULL THEN 1 ELSE 0 END) no_zip
FROM stg_philly311_ext;

-- 4. Requests per agency
SELECT agency_responsible, COUNT(*) FROM stg_philly311_ext
GROUP BY agency_responsible ORDER BY 2 DESC;

SELECT COUNT(*) FROM stg_philly311_ext
WHERE closed_datetime IS NOT NULL AND closed_datetime < requested_datetime;

SELECT
 SUM(CASE WHEN NOT REGEXP_LIKE(requested_datetime,'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\+\d{2}$') THEN 1 ELSE 0 END) bad_requested_fmt,
 SUM(CASE WHEN closed_datetime IS NOT NULL AND NOT REGEXP_LIKE(closed_datetime,'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\+\d{2}$') THEN 1 ELSE 0 END) bad_closed_fmt,
 SUM(CASE WHEN lat IS NULL OR lon IS NULL THEN 1 ELSE 0 END) no_coords,
 SUM(CASE WHEN service_notice IS NULL THEN 1 ELSE 0 END) no_notice,
 SUM(CASE WHEN expected_datetime IS NULL THEN 1 ELSE 0 END) no_expected
FROM stg_philly311_ext;
