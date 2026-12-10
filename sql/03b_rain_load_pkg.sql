ALTER TABLE rainfall_ext LOCATION ('rainfall_raw.csv');
SELECT COUNT(*) AS rows_in_ext FROM rainfall_ext;

DELETE FROM rainfall_rejected;
DELETE FROM load_report WHERE rows_read = 8;
COMMIT;

TRUNCATE TABLE rainfall_staging;
INSERT INTO rainfall_staging (district_name, obs_date, precipitation)
  SELECT district_name, obs_date, precipitation FROM rainfall_ext;
COMMIT;

SELECT COUNT(*) AS rows_in_staging  FROM rainfall_staging;
SELECT COUNT(*) AS rows_in_daily    FROM rainfall_daily;
SELECT COUNT(*) AS rows_in_rejected FROM rainfall_rejected;
SELECT report_id, rows_read, rows_loaded, rows_rejected FROM load_report;