/* Task 5: Profile the raw data to find its problems.
   I look at the staging table before cleaning it, so I know what is
   wrong and how often. I count missing customer IDs, cancelled
   invoices, negative quantities, zero or invalid prices, exact
   duplicate rows, and customers who appear with more than one
   country. I use these numbers to decide what to reject, what to
   fix, and what to keep, and I will use the same numbers in my
   load report. */

-- 1) Several problems counted in one query
SELECT COUNT(*) AS total_rows,
       COUNT(CASE WHEN TRIM(customer_id) IS NULL THEN 1 END) AS missing_customer,
       COUNT(CASE WHEN SUBSTR(invoice_no,1,1) = 'C' THEN 1 END) AS cancelled_invoice_rows,
       COUNT(CASE WHEN TO_NUMBER(quantity DEFAULT NULL ON CONVERSION ERROR) < 0 THEN 1 END) AS negative_qty,
       COUNT(CASE WHEN TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) <= 0 THEN 1 END) AS zero_or_neg_price,
       COUNT(CASE WHEN TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) IS NULL THEN 1 END) AS bad_price_format
FROM stg_online_retail;

-- 2) Exact duplicate rows (extra copies beyond the first)
SELECT NVL(SUM(cnt - 1), 0) AS extra_duplicate_rows
FROM (SELECT COUNT(*) AS cnt
      FROM stg_online_retail
      GROUP BY invoice_no, stock_code, description, quantity,
               invoice_date, unit_price, customer_id, country
      HAVING COUNT(*) > 1);

-- 3) Customers that appear with more than one country
SELECT COUNT(*) AS customers_with_many_countries
FROM (SELECT customer_id
      FROM stg_online_retail
      WHERE customer_id IS NOT NULL
      GROUP BY customer_id
      HAVING COUNT(DISTINCT country) > 1);

-- 4) Stock codes that do not look like normal product codes
SELECT stock_code, COUNT(*) AS rows_found
FROM stg_online_retail
WHERE NOT REGEXP_LIKE(stock_code, '^[0-9]')
GROUP BY stock_code
ORDER BY rows_found DESC;

/* Task 5b: Look closer at the odd rows.
   I check the negative quantities that are not cancellations and the
   rows with a zero or negative price, and I look at a few raw dates,
   so I can decide how to clean each case. */

-- Negative quantities that are NOT on a cancelled invoice
SELECT invoice_no, stock_code, description, quantity, unit_price, customer_id
FROM stg_online_retail
WHERE TO_NUMBER(quantity DEFAULT NULL ON CONVERSION ERROR) < 0
  AND SUBSTR(invoice_no,1,1) <> 'C'
FETCH FIRST 10 ROWS ONLY;

-- Rows with a zero or negative price
SELECT invoice_no, stock_code, description, quantity, unit_price
FROM stg_online_retail
WHERE TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) <= 0
FETCH FIRST 10 ROWS ONLY;

-- A few raw dates
SELECT invoice_date FROM stg_online_retail FETCH FIRST 5 ROWS ONLY;

/* Task 5c: List the customers that have more than one country.
   I look at them directly so I can confirm the rule I chose is
   sensible. GROUP BY counts the rows for each customer and country,
   and the subquery keeps only customers that appear with more than
   one country. */

SELECT customer_id, country, COUNT(*) AS rows_found
FROM stg_online_retail
WHERE customer_id IN (
        SELECT customer_id
        FROM stg_online_retail
        WHERE customer_id IS NOT NULL
        GROUP BY customer_id
        HAVING COUNT(DISTINCT country) > 1)
GROUP BY customer_id, country
ORDER BY customer_id, rows_found DESC;

/* Task 5d: Check what the letter-coded items really are.
   I look at the description and the typical price for each code, so
   I can confirm which ones are products and which are fees, postage
   or adjustments before I write the cleaning rule. */

SELECT stock_code,
       MIN(description) AS example_description,
       COUNT(*) AS rows_found,
       MIN(TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR)) AS min_price,
       MAX(TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR)) AS max_price
FROM stg_online_retail
WHERE NOT REGEXP_LIKE(stock_code, '^[0-9]')
GROUP BY stock_code
ORDER BY rows_found DESC;

/* Task 5e: Confirm the date format.
   I convert every invoice date with the month/day/year format and
   check the earliest and latest dates and how many fail. If the
   format is right, the range should run from 1 Dec 2010 to 9 Dec
   2011 and no date should fail to convert. */

SELECT MIN(d) AS first_date,
       MAX(d) AS last_date,
       COUNT(*) AS total_rows,
       COUNT(CASE WHEN d IS NULL THEN 1 END) AS failed_dates
FROM (SELECT TO_DATE(invoice_date DEFAULT NULL ON CONVERSION ERROR,
                     'MM/DD/YYYY HH24:MI') AS d
      FROM stg_online_retail);
      
/* Task 5f: Two more checks before cleaning.
   First I count prices below one cent, because my price column keeps
   two decimals and these would round to zero. Then I count stock
   codes that appear with more than one description, so I can decide
   which description each product keeps. */

SELECT COUNT(*) AS prices_below_one_cent
FROM stg_online_retail
WHERE TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) > 0
  AND TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) < 0.01;

SELECT COUNT(*) AS codes_with_many_descriptions
FROM (SELECT UPPER(stock_code) AS code
      FROM stg_online_retail
      GROUP BY UPPER(stock_code)
      HAVING COUNT(DISTINCT description) > 1);
      
/* Task 5g: Look at the raw price text for the tiny-price rows.
   I check how the price is stored in staging for BANK CHARGES and
   PADS, and what Oracle turns it into, to check the raw price text
   of the tiny prices*/

SELECT stock_code, unit_price,
       TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) AS as_number
FROM stg_online_retail
WHERE stock_code IN ('PADS','BANK CHARGES')
FETCH FIRST 10 ROWS ONLY;

/* Task 5h: Find the smallest prices directly.
   I sort the prices from smallest to largest, so the tiny values
   come first, and I show both the raw text and the converted number
   to see whether the conversion changes anything. */

SELECT stock_code, unit_price AS raw_text,
       TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) AS as_number
FROM stg_online_retail
WHERE TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) > 0
ORDER BY as_number
FETCH FIRST 10 ROWS ONLY;
  
  /* Task 5i: See examples of codes with several descriptions.
   I list a few stock codes that have more than one description,
   together with each description and how often it appears, so I can
   see why they differ and confirm that choosing the most frequent
   description is a sensible rule. */

SELECT UPPER(stock_code) AS code, description, COUNT(*) AS rows_found
FROM stg_online_retail
WHERE UPPER(stock_code) IN (
        SELECT UPPER(stock_code)
        FROM stg_online_retail
        GROUP BY UPPER(stock_code)
        HAVING COUNT(DISTINCT description) > 1
        FETCH FIRST 5 ROWS ONLY)
GROUP BY UPPER(stock_code), description
ORDER BY code, rows_found DESC;

/* Task 5j: Check what the non-cancelled negative rows are.
   I count the rows with a negative quantity that are not on a
   cancelled invoice, and how many of them also have a zero price or
   no customer. If most do, they are stock adjustments, which my
   rules already reject. */

SELECT COUNT(*) AS non_cancelled_negative,
       COUNT(CASE WHEN TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) <= 0
                  THEN 1 END) AS with_zero_price,
       COUNT(CASE WHEN TRIM(customer_id) IS NULL THEN 1 END) AS with_no_customer
FROM stg_online_retail
WHERE TO_NUMBER(quantity DEFAULT NULL ON CONVERSION ERROR) < 0
  AND SUBSTR(invoice_no,1,1) <> 'C';
  
  /* Results of the profiling checks on stg_online_retail
   Total rows ........................................ 541,909
   Missing customer ID ............................... 135,080
   Rows on cancelled invoices (start with C) ......... 9,288
   Negative quantities ............................... 10,624
   Zero or negative prices ........................... 2,517
   Prices between 0 and 0.01 ......................... 4
   Bad price formats ................................. 0
   Extra duplicate rows .............................. 5,268
   Customers with more than one country .............. 8
   Stock codes with several descriptions ............. 643
   Service or fee code rows (POST, DOT, M, etc.) ..... 2,912
   Negative quantities not on cancelled invoices ..... 1,336
     (all have a zero price and no customer ID)
   Date format: month/day/year, 01-DEC-10 to 09-DEC-11, 0 failed */