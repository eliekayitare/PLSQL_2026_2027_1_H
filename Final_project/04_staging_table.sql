/* Task 4: Create the staging table over the raw CSV.
   An external table lets me read the file as if it were a table
   without copying it. Every column is VARCHAR2 on purpose, because
   staging keeps the raw data unchanged and I fix the types later
   during cleaning. SKIP 1 ignores the header row, and REJECT LIMIT
   UNLIMITED keeps reading even if some rows are bad. */

CREATE TABLE stg_online_retail (
  invoice_no    VARCHAR2(20),
  stock_code    VARCHAR2(30),
  description   VARCHAR2(500),
  quantity      VARCHAR2(20),
  invoice_date  VARCHAR2(40),
  unit_price    VARCHAR2(20),
  customer_id   VARCHAR2(20),
  country       VARCHAR2(60)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY retail_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    CHARACTERSET AL32UTF8
    SKIP 1
    FIELDS CSV WITH EMBEDDED
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('online_retail.csv')
)
REJECT LIMIT UNLIMITED;

SELECT directory_name, directory_path
FROM all_directories
WHERE directory_name = 'RETAIL_DIR';

SELECT COUNT(*)
FROM stg_online_retail;

SELECT * FROM stg_online_retail FETCH FIRST 10 ROWS ONLY;
