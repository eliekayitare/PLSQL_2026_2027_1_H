-- Historical aggregates only. Access is through SL_CASE_API, with no direct grants.
CREATE OR REPLACE VIEW sl_v_historical_buildings AS
SELECT p.nyc_bin, COUNT(*) AS violation_count
FROM sl_violations v JOIN sl_properties p ON p.property_id = v.property_id
WHERE v.source_system = 'NYC_DOB_BIS' AND p.nyc_bin IS NOT NULL
GROUP BY p.nyc_bin
WITH READ ONLY;

CREATE OR REPLACE VIEW sl_v_historical_boroughs AS
SELECT COALESCE(TRIM(p.borough), 'Unknown') AS borough_code, COUNT(*) AS violation_count
FROM sl_violations v LEFT JOIN sl_properties p ON p.property_id = v.property_id
WHERE v.source_system = 'NYC_DOB_BIS'
GROUP BY COALESCE(TRIM(p.borough), 'Unknown')
WITH READ ONLY;
