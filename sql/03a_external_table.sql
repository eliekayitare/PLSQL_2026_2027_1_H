-- Phase 3: external table over the Open-Meteo CSV (run as CROPINS)
--
-- ONE-TIME ADMIN STEP (run as SYSTEM in XEPDB1, not part of the project schema):
--   CREATE OR REPLACE DIRECTORY rain_dir AS 'C:\oracle_data\rain';
--   GRANT READ, WRITE ON DIRECTORY rain_dir TO cropins;
--
-- The CSV is produced by download_rainfall.py (Open-Meteo Historical Weather API)
-- and saved as C:\oracle_data\rain\rainfall_raw.csv (109,590 data rows + header).
-- On Windows the file needs CR+LF line endings (Python writes them by default).

CREATE TABLE rainfall_ext (
  district_name  VARCHAR2(100),
  obs_date       VARCHAR2(30),
  precipitation  VARCHAR2(30)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY rain_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    SKIP 1
    BADFILE rain_dir:'rainfall_ext.bad'
    LOGFILE rain_dir:'rainfall_ext.log'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
    (district_name, obs_date, precipitation)
  )
  LOCATION ('rainfall_raw.csv')
)
REJECT LIMIT UNLIMITED;

-- Check: should return 109590
SELECT COUNT(*) AS rows_in_ext FROM rainfall_ext;
