
ALTER TABLE service_types ADD (is_information CHAR(1) DEFAULT 'N' NOT NULL);
ALTER TABLE service_types ADD CONSTRAINT ck_st_info CHECK (is_information IN ('Y','N'));

UPDATE service_types SET is_information = 'Y'
WHERE UPPER(TRIM(service_name)) = 'INFORMATION REQUEST';
COMMIT;

CREATE OR REPLACE VIEW v_resolution_data AS
SELECT r.request_id, r.service_type_id, r.agency_id, r.area_id,
       r.requested_at, r.closed_at, r.resolution_hours
FROM service_requests r
JOIN service_types t ON t.service_type_id = r.service_type_id
WHERE r.closed_at IS NOT NULL
  AND r.resolution_hours IS NOT NULL
  AND t.is_information = 'N';

SELECT COUNT(*) closed_services,
       SUM(CASE WHEN resolution_hours = 0 THEN 1 ELSE 0 END) zero_hours,
       ROUND(MEDIAN(resolution_hours),1) median_h,
       ROUND(AVG(resolution_hours),1) avg_h
FROM v_resolution_data;