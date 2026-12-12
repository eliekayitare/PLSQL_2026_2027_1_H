-- Prerequisite: a DBA must create DIRECTORY DATA_DIR pointing to a folder that
-- the Oracle database server can read and grant READ on it to this schema.
-- Put AWS_Honeypot_marx-geo.csv in that server-side folder before importing.
-- Oracle writes rejected physical CSV records to the configured BADFILE.

CREATE TABLE ext_aws_honeypot (
  event_datetime       VARCHAR2(50),
  host_name            VARCHAR2(80),
  source_ip_numeric    VARCHAR2(30),
  protocol_code        VARCHAR2(20),
  event_type           VARCHAR2(20),
  source_port          VARCHAR2(15),
  destination_port     VARCHAR2(15),
  source_ip_text       VARCHAR2(30),
  country_code         VARCHAR2(8),
  country_name         VARCHAR2(120),
  locale_name          VARCHAR2(120),
  locale_abbr          VARCHAR2(30),
  postal_code          VARCHAR2(20),
  latitude_text        VARCHAR2(30),
  longitude_text       VARCHAR2(30),
  trailing_field       VARCHAR2(100)
)
ORGANIZATION EXTERNAL
(
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY DATA_DIR
  ACCESS PARAMETERS
  (
    RECORDS DELIMITED BY 0x'0D'
    CHARACTERSET AL32UTF8
    SKIP 1
    BADFILE DATA_DIR:'aws_honeypot.bad'
    LOGFILE DATA_DIR:'aws_honeypot.log'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('AWS_Honeypot_marx-geo.csv')
)
REJECT LIMIT UNLIMITED;

