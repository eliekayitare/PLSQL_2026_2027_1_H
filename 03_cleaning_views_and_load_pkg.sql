-- =====================================================================
-- 03_cleaning_views_and_load_pkg.sql
-- Staging -> clean tables. Run as FOOD_ADMIN.
-- BEFORE running data_load_pkg: import food_filtered.csv into STG_PRODUCTS
-- (SQL Developer: right-click STG_PRODUCTS > Import Data, match by name).
-- =====================================================================

-- v_stg_clean: converts text to numbers and gives each staging row
-- ONE reason for rejection (first failing rule) or NULL if accepted.
CREATE OR REPLACE VIEW v_stg_clean AS
WITH base AS (
  SELECT TRIM(code) AS code,
         SUBSTR(TRIM(product_name),1,500) AS pname,
         SUBSTR(TRIM(REGEXP_SUBSTR(brands,'[^,]+',1,1)),1,200) AS brand,
         CASE WHEN manufacturing_places LIKE '%Rwanda%' THEN 'Y' ELSE 'N' END AS is_local,
         TO_DATE(SUBSTR(created_datetime,1,10) DEFAULT NULL ON CONVERSION ERROR,'YYYY-MM-DD') AS added,
         TO_NUMBER(energy_100g DEFAULT NULL ON CONVERSION ERROR) AS kj,
         TO_NUMBER(fat_100g    DEFAULT NULL ON CONVERSION ERROR) AS fat_g,
         TO_NUMBER(sugars_100g DEFAULT NULL ON CONVERSION ERROR) AS sugar_g,
         TO_NUMBER(salt_100g   DEFAULT NULL ON CONVERSION ERROR) AS salt_g,
         CASE WHEN LOWER(TRIM(nutriscore_grade)) IN ('a','b','c','d','e')
              THEN UPPER(TRIM(nutriscore_grade)) END AS grade,
         ROW_NUMBER() OVER (PARTITION BY TRIM(code) ORDER BY ROWID) AS rn
  FROM stg_products
),
calc AS (
  SELECT b.*, ROUND(b.kj / 4.184, 2) AS kcal FROM base b      -- kJ -> kcal
)
SELECT code, pname, brand, is_local, added, kcal, fat_g, sugar_g, salt_g, grade,
  CASE
    WHEN code IS NULL OR NOT REGEXP_LIKE(code,'^[0-9]{8,14}$')
      THEN 'Invalid barcode (must be 8 to 14 digits)'
    WHEN pname IS NULL
      THEN 'Missing product name'
    WHEN rn > 1
      THEN 'Duplicate barcode (rule 7)'
    WHEN sugar_g IS NULL OR salt_g IS NULL OR fat_g IS NULL OR kj IS NULL
      THEN 'Missing or non-numeric nutrition values'
    WHEN sugar_g NOT BETWEEN 0 AND 100 OR salt_g NOT BETWEEN 0 AND 100
      OR fat_g NOT BETWEEN 0 AND 100
      THEN 'Nutrient value out of range 0-100 (rule 1)'
    WHEN kcal NOT BETWEEN 0 AND 1000
      THEN 'Energy value out of range'
    WHEN kcal < (fat_g * 9 + sugar_g * 4) * 0.5
      THEN 'Energy inconsistent with fat and sugar'
  END AS reason
FROM calc;

-- v_product_tokens: splits comma lists into one value per row
CREATE OR REPLACE VIEW v_product_tokens AS
WITH n AS (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= 30)
SELECT p.product_id, 'CATEGORY' AS kind,
       SUBSTR(TRIM(REGEXP_SUBSTR(s.categories_en,'[^,]+',1,n.n)),1,200) AS token
FROM stg_products s
JOIN products p ON p.barcode = TRIM(s.code)
JOIN n ON n.n <= REGEXP_COUNT(s.categories_en, ',') + 1
UNION ALL
SELECT p.product_id, 'COUNTRY',
       SUBSTR(TRIM(REGEXP_SUBSTR(s.countries_en,'[^,]+',1,n.n)),1,100)
FROM stg_products s
JOIN products p ON p.barcode = TRIM(s.code)
JOIN n ON n.n <= REGEXP_COUNT(s.countries_en, ',') + 1
UNION ALL
SELECT p.product_id, 'LABEL',
       SUBSTR(TRIM(REGEXP_SUBSTR(s.labels_en,'[^,]+',1,n.n)),1,200)
FROM stg_products s
JOIN products p ON p.barcode = TRIM(s.code)
JOIN n ON n.n <= REGEXP_COUNT(s.labels_en, ',') + 1
UNION ALL
SELECT p.product_id, 'ADDITIVE',
       SUBSTR(TRIM(REGEXP_SUBSTR(s.additives_en,'[^,]+',1,n.n)),1,200)
FROM stg_products s
JOIN products p ON p.barcode = TRIM(s.code)
JOIN n ON n.n <= REGEXP_COUNT(s.additives_en, ',') + 1;

-- Preview (loads nothing): accepted vs rejected by reason
-- SELECT NVL(reason,'ACCEPTED') AS result, COUNT(*) FROM v_stg_clean GROUP BY reason ORDER BY 2 DESC;

-- ---------------------------------------------------------------------
-- data_load_pkg: BULK COLLECT + FORALL, custom exception, load report
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE data_load_pkg AS
  e_empty_staging EXCEPTION;
  PROCEDURE reset_data;
  PROCEDURE load_products;
  PROCEDURE load_links;
  PROCEDURE print_report;
  PROCEDURE run_all;
END data_load_pkg;
/

CREATE OR REPLACE PACKAGE BODY data_load_pkg AS

  c_batch CONSTANT PLS_INTEGER := 2000;

  -- Empties all loaded data (children first) so the load can be re-run.
  PROCEDURE reset_data IS
  BEGIN
    DELETE FROM alerts;
    DELETE FROM watchlist;
    DELETE FROM inspection_notes;
    DELETE FROM product_additives;
    DELETE FROM product_labels;
    DELETE FROM product_countries;
    DELETE FROM product_categories;
    DELETE FROM nutrition_values;
    DELETE FROM products;
    DELETE FROM additives;
    DELETE FROM labels;
    DELETE FROM countries;
    DELETE FROM categories;
    DELETE FROM brands;
    DELETE FROM rejected_rows;
    COMMIT;
  END reset_data;

  -- Good rows -> products + nutrition_values, bad rows -> rejected_rows.
  PROCEDURE load_products IS
    CURSOR c_stg IS
      SELECT code, pname, brand, is_local, added, kcal,
             fat_g, sugar_g, salt_g, grade, reason
      FROM v_stg_clean;

    TYPE t_str IS TABLE OF VARCHAR2(600) INDEX BY PLS_INTEGER;
    TYPE t_num IS TABLE OF NUMBER        INDEX BY PLS_INTEGER;
    TYPE t_dat IS TABLE OF DATE          INDEX BY PLS_INTEGER;
    TYPE t_idx IS TABLE OF PLS_INTEGER   INDEX BY PLS_INTEGER;

    a_code t_str; a_pname t_str; a_brand t_str; a_local t_str;
    a_added t_dat; a_kcal t_num; a_fat t_num; a_sugar t_num; a_salt t_num;
    a_grade t_str; a_reason t_str;
    g_idx t_idx;  -- positions of accepted rows
    b_idx t_idx;  -- positions of rejected rows

    v_stg NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_stg FROM stg_products;
    IF v_stg = 0 THEN
      RAISE e_empty_staging;
    END IF;

    INSERT INTO brands (brand_name)
    SELECT DISTINCT b FROM (
      SELECT SUBSTR(TRIM(REGEXP_SUBSTR(brands,'[^,]+',1,1)),1,200) AS b
      FROM stg_products)
    WHERE b IS NOT NULL;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO a_code, a_pname, a_brand, a_local, a_added,
            a_kcal, a_fat, a_sugar, a_salt, a_grade, a_reason
      LIMIT c_batch;
      EXIT WHEN a_code.COUNT = 0;

      g_idx.DELETE;
      b_idx.DELETE;
      FOR i IN 1 .. a_code.COUNT LOOP
        IF a_reason(i) IS NULL THEN
          g_idx(g_idx.COUNT + 1) := i;
        ELSE
          b_idx(b_idx.COUNT + 1) := i;
        END IF;
      END LOOP;

      FORALL k IN VALUES OF g_idx
        INSERT INTO products (barcode, product_name, brand_id, is_local, added_date)
        VALUES (a_code(k), a_pname(k),
                (SELECT brand_id FROM brands WHERE brand_name = a_brand(k)),
                a_local(k), a_added(k));

      FORALL k IN VALUES OF g_idx
        INSERT INTO nutrition_values
               (product_id, energy_kcal, fat_g, sugar_g, salt_g, grade)
        VALUES ((SELECT product_id FROM products WHERE barcode = a_code(k)),
                a_kcal(k), a_fat(k), a_sugar(k), a_salt(k), a_grade(k));

      FORALL k IN VALUES OF b_idx
        INSERT INTO rejected_rows (barcode, product_name, reason)
        VALUES (a_code(k), a_pname(k), a_reason(k));
    END LOOP;
    CLOSE c_stg;
    COMMIT;
  END load_products;

  -- Categories, countries, labels, additives and their link tables.
  PROCEDURE load_links IS
  BEGIN
    INSERT INTO categories (category_name)
    SELECT DISTINCT token FROM v_product_tokens
    WHERE kind = 'CATEGORY' AND token IS NOT NULL;
    INSERT INTO product_categories (product_id, category_id)
    SELECT DISTINCT t.product_id, c.category_id
    FROM v_product_tokens t JOIN categories c ON c.category_name = t.token
    WHERE t.kind = 'CATEGORY';

    INSERT INTO countries (country_name)
    SELECT DISTINCT token FROM v_product_tokens
    WHERE kind = 'COUNTRY' AND token IS NOT NULL;
    INSERT INTO product_countries (product_id, country_id)
    SELECT DISTINCT t.product_id, c.country_id
    FROM v_product_tokens t JOIN countries c ON c.country_name = t.token
    WHERE t.kind = 'COUNTRY';

    INSERT INTO labels (label_name)
    SELECT DISTINCT token FROM v_product_tokens
    WHERE kind = 'LABEL' AND token IS NOT NULL;
    INSERT INTO product_labels (product_id, label_id)
    SELECT DISTINCT t.product_id, l.label_id
    FROM v_product_tokens t JOIN labels l ON l.label_name = t.token
    WHERE t.kind = 'LABEL';

    -- additive tokens look like 'E296 - Malic acid'; keep only real E-codes
    INSERT INTO additives (e_code, additive_name)
    SELECT code, MAX(nm) FROM (
      SELECT UPPER(REGEXP_SUBSTR(token,'^[^ ]+')) AS code,
             CASE WHEN INSTR(token,' - ') > 0
                  THEN TRIM(SUBSTR(token, INSTR(token,' - ') + 3)) END AS nm
      FROM v_product_tokens
      WHERE kind = 'ADDITIVE' AND REGEXP_LIKE(token,'^E[0-9]'))
    GROUP BY code;
    INSERT INTO product_additives (product_id, additive_id)
    SELECT DISTINCT t.product_id, a.additive_id
    FROM v_product_tokens t
    JOIN additives a ON a.e_code = UPPER(REGEXP_SUBSTR(t.token,'^[^ ]+'))
    WHERE t.kind = 'ADDITIVE' AND REGEXP_LIKE(t.token,'^E[0-9]');

    -- starting flagged list for rule 3 (to be confirmed by the nutritionist)
    UPDATE additives
       SET is_flagged = 'Y',
           flag_reason = 'Starting list: to be confirmed by nutritionist'
     WHERE e_code IN ('E102','E104','E110','E122','E124','E129',
                      'E171','E211','E250','E251');
    COMMIT;
  END load_links;

  PROCEDURE print_report IS
    v_stg NUMBER; v_ok NUMBER; v_rej NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_stg FROM stg_products;
    SELECT COUNT(*) INTO v_ok  FROM products;
    SELECT COUNT(*) INTO v_rej FROM rejected_rows;
    DBMS_OUTPUT.PUT_LINE('===== LOAD REPORT =====');
    DBMS_OUTPUT.PUT_LINE('Rows in staging : ' || v_stg);
    DBMS_OUTPUT.PUT_LINE('Loaded          : ' || v_ok);
    DBMS_OUTPUT.PUT_LINE('Rejected        : ' || v_rej);
    DBMS_OUTPUT.PUT_LINE('--- Rejections by reason ---');
    FOR r IN (SELECT reason, COUNT(*) AS n FROM rejected_rows
              GROUP BY reason ORDER BY n DESC) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.reason, 50) || r.n);
    END LOOP;
  END print_report;

  PROCEDURE run_all IS
  BEGIN
    reset_data;
    load_products;
    load_links;
    print_report;
  EXCEPTION
    WHEN e_empty_staging THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20010,
        'Staging table is empty: import the CSV into STG_PRODUCTS first.');
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END run_all;

END data_load_pkg;
/