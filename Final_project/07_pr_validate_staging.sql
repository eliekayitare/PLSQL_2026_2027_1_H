
/* Task 7: Validate every staging row with PL/SQL.
   I read the staging table through a cursor in batches of 10,000 rows
   (BULK COLLECT ... LIMIT) and check each row against my rules in a
   fixed order, so each rejected row gets the first reason it breaks:
   duplicate, missing or invalid customer, non-product code, invalid
   quantity, invalid price (below 0.01) or invalid date. Good rows go
   to clean_rows and bad rows go to rejected_rows with the reason,
   both inserted in one step per batch with FORALL. At the end I print
   how many rows were read, loaded and rejected. */

CREATE OR REPLACE PROCEDURE pr_validate_staging IS
  CURSOR c_stg IS
    SELECT invoice_no, stock_code, description, quantity, invoice_date,
           unit_price, customer_id, country,
           TO_NUMBER(quantity DEFAULT NULL ON CONVERSION ERROR) AS qty_num,
           TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) AS price_num,
           TO_DATE(invoice_date DEFAULT NULL ON CONVERSION ERROR,
                   'MM/DD/YYYY HH24:MI') AS inv_date,
           TO_NUMBER(TRIM(customer_id) DEFAULT NULL ON CONVERSION ERROR) AS cust_num,
           ROW_NUMBER() OVER (PARTITION BY invoice_no, stock_code, description,
                                           quantity, invoice_date, unit_price,
                                           customer_id, country
                              ORDER BY invoice_no) AS rn
    FROM stg_online_retail;

  TYPE t_stg   IS TABLE OF c_stg%ROWTYPE;
  TYPE t_clean IS TABLE OF clean_rows%ROWTYPE;
  TYPE t_txt   IS TABLE OF VARCHAR2(1000);

  v_rows     t_stg;
  v_good     t_clean := t_clean();
  v_rej_src  t_txt   := t_txt();
  v_rej_why  t_txt   := t_txt();
  v_g        clean_rows%ROWTYPE;
  v_reason   VARCHAR2(200);
  v_total    NUMBER := 0;
  v_ok       NUMBER := 0;
  v_bad      NUMBER := 0;
BEGIN
  DELETE FROM clean_rows;
  DELETE FROM rejected_rows;

  OPEN c_stg;
  LOOP
    FETCH c_stg BULK COLLECT INTO v_rows LIMIT 10000;
    EXIT WHEN v_rows.COUNT = 0;

    v_good.DELETE;
    v_rej_src.DELETE;
    v_rej_why.DELETE;

    FOR i IN 1 .. v_rows.COUNT LOOP
      IF v_rows(i).rn > 1 THEN
        v_reason := 'exact duplicate row';
      ELSIF TRIM(v_rows(i).invoice_no) IS NULL THEN
        v_reason := 'missing invoice number';
      ELSIF TRIM(v_rows(i).customer_id) IS NULL THEN
        v_reason := 'missing customer ID';
      ELSIF v_rows(i).cust_num IS NULL THEN
        v_reason := 'invalid customer ID';
      ELSIF TRIM(v_rows(i).stock_code) IS NULL THEN
        v_reason := 'missing stock code';
      ELSIF UPPER(TRIM(v_rows(i).stock_code)) IN
            ('POST','DOT','M','C2','D','S','BANK CHARGES','AMAZONFEE','CRUK','B') THEN
        v_reason := 'non-product line (postage, fee or adjustment)';
      ELSIF TRIM(v_rows(i).country) IS NULL THEN
        v_reason := 'missing country';
      ELSIF v_rows(i).qty_num IS NULL OR v_rows(i).qty_num = 0 THEN
        v_reason := 'invalid quantity';
      ELSIF v_rows(i).qty_num < 0 AND SUBSTR(v_rows(i).invoice_no, 1, 1) <> 'C' THEN
        v_reason := 'negative quantity on a non-cancelled invoice';
      ELSIF v_rows(i).price_num IS NULL OR v_rows(i).price_num < 0.01 THEN
        v_reason := 'invalid price (below 0.01)';
      ELSIF v_rows(i).inv_date IS NULL THEN
        v_reason := 'invalid invoice date';
      ELSE
        v_reason := NULL;
      END IF;

      IF v_reason IS NULL THEN
        v_g.invoice_no   := TRIM(v_rows(i).invoice_no);
        v_g.stock_code   := UPPER(TRIM(v_rows(i).stock_code));
        v_g.description  := TRIM(v_rows(i).description);
        v_g.quantity     := v_rows(i).qty_num;
        v_g.invoice_date := v_rows(i).inv_date;
        v_g.unit_price   := v_rows(i).price_num;
        v_g.customer_id  := v_rows(i).cust_num;
        v_g.country      := TRIM(v_rows(i).country);
        v_good.EXTEND;
        v_good(v_good.LAST) := v_g;
      ELSE
        v_rej_src.EXTEND;
        v_rej_src(v_rej_src.LAST) := SUBSTR(
              v_rows(i).invoice_no || '|' || v_rows(i).stock_code || '|' ||
              SUBSTR(v_rows(i).description, 1, 150) || '|' || v_rows(i).quantity || '|' ||
              v_rows(i).invoice_date || '|' || v_rows(i).unit_price || '|' ||
              v_rows(i).customer_id || '|' || v_rows(i).country, 1, 1000);
        v_rej_why.EXTEND;
        v_rej_why(v_rej_why.LAST) := v_reason;
      END IF;
    END LOOP;

    IF v_good.COUNT > 0 THEN
      FORALL i IN 1 .. v_good.COUNT
        INSERT INTO clean_rows VALUES v_good(i);
    END IF;

    IF v_rej_src.COUNT > 0 THEN
      FORALL i IN 1 .. v_rej_src.COUNT
        INSERT INTO rejected_rows (source_row, reason)
        VALUES (v_rej_src(i), v_rej_why(i));
    END IF;

    v_total := v_total + v_rows.COUNT;
    v_ok    := v_ok    + v_good.COUNT;
    v_bad   := v_bad   + v_rej_src.COUNT;
  END LOOP;
  CLOSE c_stg;
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('Rows read:     ' || v_total);
  DBMS_OUTPUT.PUT_LINE('Rows loaded:   ' || v_ok);
  DBMS_OUTPUT.PUT_LINE('Rows rejected: ' || v_bad);
END pr_validate_staging;
/

SET SERVEROUTPUT ON
EXEC pr_validate_staging;