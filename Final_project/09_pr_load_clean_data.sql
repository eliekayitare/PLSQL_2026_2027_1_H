/* Task 9: Fill my real tables from the validated rows.
   I load the parent tables first, because the child tables need them
   to exist: countries, then customers, products, invoices, and last
   invoice_lines. Where the same customer appears with two countries
   or the same product with several descriptions, I keep the value
   that appears most often (ties go alphabetically) so the result is
   always the same. For each invoice I keep the earliest date and
   mark it CANCELLED when the number starts with C. Cancelled lines
   are stored with a positive quantity, since the invoice status
   already says it was a cancellation. The delete lines at the top
   let me rerun the load safely while no returns exist yet. */

CREATE OR REPLACE PROCEDURE pr_load_clean_data IS
BEGIN
  DELETE FROM invoice_lines;
  DELETE FROM invoices;
  DELETE FROM customers;
  DELETE FROM products;
  DELETE FROM countries;

  INSERT INTO countries (country_name)
  SELECT DISTINCT country FROM clean_rows;
  DBMS_OUTPUT.PUT_LINE('countries:     ' || SQL%ROWCOUNT);

  INSERT INTO customers (customer_id, country_id, status)
  SELECT t.customer_id, c.country_id, 'ACTIVE'
  FROM (SELECT customer_id, country,
               ROW_NUMBER() OVER (PARTITION BY customer_id
                                  ORDER BY COUNT(*) DESC, country) AS rn
        FROM clean_rows
        GROUP BY customer_id, country) t
  JOIN countries c ON c.country_name = t.country
  WHERE t.rn = 1;
  DBMS_OUTPUT.PUT_LINE('customers:     ' || SQL%ROWCOUNT);

  INSERT INTO products (stock_code, description)
  SELECT s.stock_code, d.description
  FROM (SELECT DISTINCT stock_code FROM clean_rows) s
  LEFT JOIN (SELECT stock_code, description,
                    ROW_NUMBER() OVER (PARTITION BY stock_code
                                       ORDER BY COUNT(*) DESC, description) AS rn
             FROM clean_rows
             WHERE description IS NOT NULL
             GROUP BY stock_code, description) d
         ON d.stock_code = s.stock_code AND d.rn = 1;
  DBMS_OUTPUT.PUT_LINE('products:      ' || SQL%ROWCOUNT);

  INSERT INTO invoices (invoice_no, customer_id, invoice_date, status, total_amount)
  SELECT invoice_no,
         MIN(customer_id),
         MIN(invoice_date),
         CASE WHEN SUBSTR(invoice_no, 1, 1) = 'C' THEN 'CANCELLED' ELSE 'ACTIVE' END,
         SUM(ABS(quantity) * unit_price)
  FROM clean_rows
  GROUP BY invoice_no;
  DBMS_OUTPUT.PUT_LINE('invoices:      ' || SQL%ROWCOUNT);

  INSERT INTO invoice_lines (invoice_no, stock_code, quantity, unit_price)
  SELECT invoice_no, stock_code, ABS(quantity), unit_price
  FROM clean_rows;
  DBMS_OUTPUT.PUT_LINE('invoice_lines: ' || SQL%ROWCOUNT);

  COMMIT;
END pr_load_clean_data;
/

SET SERVEROUTPUT ON
EXEC pr_load_clean_data;