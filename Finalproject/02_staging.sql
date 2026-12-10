-- =====================================================================
-- File 02: STAGING. Raw CSV -> Oracle, exactly as it is (nothing cleaned).
-- Everything is VARCHAR2 on purpose: staging must never reject a row
-- because of a bad format. Cleaning is done later in PL/SQL (file 03).
-- =====================================================================

-- ---------- STEP A (run as a DBA, e.g. SYSTEM) ----------
-- The path is a folder ON THE DATABASE SERVER (not your laptop, unless
-- Oracle is installed on it). Put wpdx_enhanced__1_.csv in that folder.
--   Local install (Windows): 'C:\wpdx_data'
--   Docker: copy the file in first, e.g.
--     docker cp wpdx_enhanced__1_.csv <container>:/opt/oracle/wpdx_data/
--     and use '/opt/oracle/wpdx_data'
-- CREATE OR REPLACE DIRECTORY wpdx_dir AS 'C:\wpdx_data';
-- GRANT READ, WRITE ON DIRECTORY wpdx_dir TO your_project_user;

-- ---------- STEP B (run as your project user) ----------
-- The external table reads the CSV file directly, no loading step.
-- Only the first 45 of the 54 CSV columns are defined: the other 9 are the
-- empty prediction columns and distance extras, and Oracle ignores trailing
-- fields that are not defined.
CREATE TABLE stg_wpdx_ext (
  lat_deg VARCHAR2(4000), lon_deg VARCHAR2(4000), status_id VARCHAR2(4000),
  report_date VARCHAR2(4000), source VARCHAR2(4000),
  water_source_clean VARCHAR2(4000), water_tech_clean VARCHAR2(4000),
  clean_country_id VARCHAR2(4000), clean_country_name VARCHAR2(4000),
  clean_adm1 VARCHAR2(4000), clean_adm2 VARCHAR2(4000),
  clean_adm3 VARCHAR2(4000), clean_adm4 VARCHAR2(4000),
  activity_id VARCHAR2(4000), scheme_id VARCHAR2(4000), wpdx_id VARCHAR2(4000),
  install_year VARCHAR2(4000), installer VARCHAR2(4000),
  rehab_year VARCHAR2(4000), rehabilitator VARCHAR2(4000),
  management_clean VARCHAR2(4000), pay_clean VARCHAR2(4000),
  status_clean VARCHAR2(4000), fecal_coliform_presence VARCHAR2(4000),
  fecal_coliform_value VARCHAR2(4000), subjective_quality VARCHAR2(4000),
  notes VARCHAR2(4000), local_population VARCHAR2(4000),
  assigned_population VARCHAR2(4000), facility_type VARCHAR2(4000),
  water_source_category VARCHAR2(4000), water_tech_category VARCHAR2(4000),
  created_timestamp VARCHAR2(4000), dataset_title VARCHAR2(4000),
  rehab_priority VARCHAR2(4000), would_gain_access VARCHAR2(4000),
  usage_cap VARCHAR2(4000), criticality VARCHAR2(4000), pressure VARCHAR2(4000),
  distance_to_primary VARCHAR2(4000), distance_to_secondary VARCHAR2(4000),
  distance_to_tertiary VARCHAR2(4000), distance_to_city VARCHAR2(4000),
  distance_to_town VARCHAR2(4000), is_urban VARCHAR2(4000)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY wpdx_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    SKIP 1                                   -- skip the header line
    BADFILE wpdx_dir:'stg_wpdx.bad'          -- rows it could not parse
    LOGFILE wpdx_dir:'stg_wpdx.log'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('wpdx.csv')
)
REJECT LIMIT UNLIMITED;

-- Quick check: should return about 98,760 (the HXL tag row is still in here,
-- and 4 rows with line breaks inside quotes go to the .bad file).
SELECT COUNT(*) FROM stg_wpdx_ext;

-- Copy into a normal table. Reading a file is slow; reading a table is fast,
-- and the load package reads from this table.
CREATE TABLE stg_wpdx AS SELECT * FROM stg_wpdx_ext;

-- Note: row 1 of stg_wpdx is the HXL tag row (lat_deg = '#geo+lat').
-- The load package filters it out with  WHERE lat_deg NOT LIKE '#%'.