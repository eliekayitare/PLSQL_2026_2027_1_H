/* Task 6: Create a table for the validated rows.
   I keep the rows that pass all my checks in a separate table with
   proper data types (numbers, dates), so my real tables can be loaded
   from clean data and the raw staging table stays untouched. */

CREATE TABLE clean_rows (
  invoice_no    VARCHAR2(20),
  stock_code    VARCHAR2(30),
  description   VARCHAR2(500),
  quantity      NUMBER(10),
  invoice_date  DATE,
  unit_price    NUMBER(10,2),
  customer_id   NUMBER(10),
  country       VARCHAR2(60)
);


