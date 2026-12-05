CREATE TABLE stg_philly311_ext (
  objectid VARCHAR2(50), service_request_id VARCHAR2(50),
  status VARCHAR2(50), status_notes VARCHAR2(4000),
  service_name VARCHAR2(500), service_code VARCHAR2(50),
  agency_responsible VARCHAR2(500), service_notice VARCHAR2(100),
  requested_datetime VARCHAR2(50), updated_datetime VARCHAR2(50),
  expected_datetime VARCHAR2(50), address VARCHAR2(500),
  zipcode VARCHAR2(20), media_url VARCHAR2(4000),
  lat VARCHAR2(50), lon VARCHAR2(50), subject VARCHAR2(4000),
  closed_datetime VARCHAR2(50), gdb_geomattr_data VARCHAR2(4000),
  service_type VARCHAR2(500)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    SKIP 1
    FIELDS CSV WITH EMBEDDED
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('public_cases_fc.csv')
)
REJECT LIMIT UNLIMITED;


SELECT COUNT(*) FROM stg_philly311_ext;