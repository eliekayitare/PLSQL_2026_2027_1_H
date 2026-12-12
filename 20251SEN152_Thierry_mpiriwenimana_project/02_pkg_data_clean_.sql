-- =====================================================================
-- PKG_DATA_CLEAN  (adds duplicates, outlier flags, rollback)
-- Run as user PHARMA with F5 (Run Script).
-- Then:  SET SERVEROUTPUT ON
--        EXEC pkg_data_clean.run_all;
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_data_clean AS
  FUNCTION clean_country(p_name IN VARCHAR2) RETURN VARCHAR2;
  FUNCTION to_num(p_text IN VARCHAR2) RETURN NUMBER;
  FUNCTION to_dt(p_text IN VARCHAR2) RETURN DATE;

  PROCEDURE reset_data;
  PROCEDURE load_lookups;
  PROCEDURE load_inflation;
  PROCEDURE load_shipments;
  PROCEDURE print_report;
  PROCEDURE run_all;
END pkg_data_clean;
/

CREATE OR REPLACE PACKAGE BODY pkg_data_clean AS

  -- ---------------- private types ----------------
  TYPE t_map IS TABLE OF NUMBER INDEX BY VARCHAR2(500);
  TYPE t_num_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  TYPE t_int_tab IS TABLE OF PLS_INTEGER INDEX BY PLS_INTEGER;

  e_bulk_errors EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bulk_errors, -24381);

  -- ---------------- private helpers ----------------
  FUNCTION get_id(p_map IN t_map, p_key IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    IF p_key IS NOT NULL THEN
      IF p_map.EXISTS(p_key) THEN
        RETURN p_map(p_key);
      END IF;
    END IF;
    RETURN NULL;
  END get_id;

  FUNCTION product_key(p_desc IN VARCHAR2, p_dose IN VARCHAR2, p_form IN VARCHAR2)
    RETURN VARCHAR2 IS
  BEGIN
    RETURN UPPER(TRIM(p_desc)) || '|' || UPPER(NVL(TRIM(p_dose), '~')) || '|' ||
           UPPER(NVL(TRIM(p_form), '~'));
  END product_key;

  FUNCTION start_load(p_source IN VARCHAR2) RETURN NUMBER IS
    l_id NUMBER;
  BEGIN
    INSERT INTO load_report (source_name, run_by)
    VALUES (p_source, USER)
    RETURNING load_id INTO l_id;
    RETURN l_id;
  END start_load;

  PROCEDURE finish_load(p_id IN NUMBER, p_read IN NUMBER,
                        p_loaded IN NUMBER, p_rejected IN NUMBER) IS
  BEGIN
    UPDATE load_report
       SET rows_read     = p_read,
           rows_loaded   = p_loaded,
           rows_rejected = p_rejected,
           finished_at   = SYSTIMESTAMP
     WHERE load_id = p_id;
    COMMIT;
  END finish_load;

  -- one rejected row -> rejected_rows (with the reason and the original text)
  PROCEDURE log_reject(p_load IN NUMBER, p_source IN VARCHAR2, p_id IN VARCHAR2,
                       p_reason IN VARCHAR2, p_original IN VARCHAR2) IS
  BEGIN
    INSERT INTO rejected_rows (load_id, source_name, source_row_id, reason, raw_data)
    VALUES (p_load, p_source, SUBSTR(p_id, 1, 50), SUBSTR(p_reason, 1, 400),
            SUBSTR(p_original, 1, 4000));
  END log_reject;

  -- ---------------- public helper functions ----------------
  FUNCTION clean_country(p_name IN VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(300);
  BEGIN
    v := TRIM(p_name);
    IF v IS NULL THEN
      RETURN NULL;
    END IF;
    IF REGEXP_LIKE(v, '^C.{1,3}te d''Ivoire$', 'i') THEN
      RETURN 'Cote d''Ivoire';
    END IF;
    IF UPPER(v) = 'CONGO, DRC' THEN
      RETURN 'Congo, Dem. Rep.';
    ELSIF UPPER(v) = 'SWAZILAND' THEN
      RETURN 'Eswatini';
    ELSIF UPPER(v) = 'VIETNAM' THEN
      RETURN 'Viet Nam';
    ELSIF UPPER(v) = 'KYRGYZSTAN' THEN
      RETURN 'Kyrgyz Republic';
    END IF;
    RETURN v;
  END clean_country;

  -- Text -> number. Handles up to 20 decimals and scientific notation
  -- like -9.17e-07. Returns NULL when the text is not a number.
  -- No number format model is used: the text is checked with a pattern,
  -- split into sign, whole part, decimals (first 15) and exponent, then
  -- rebuilt. This does not depend on the computer's decimal-point setting.
  FUNCTION to_num(p_text IN VARCHAR2) RETURN NUMBER IS
    v      VARCHAR2(100);
    l_sgn  NUMBER := 1;
    l_exp  NUMBER := 0;
    l_int  VARCHAR2(100);
    l_frac VARCHAR2(100);
    l_res  NUMBER;
    pos    PLS_INTEGER;
  BEGIN
    v := UPPER(TRIM(p_text));
    IF v IS NULL THEN
      RETURN NULL;
    END IF;
    IF NOT REGEXP_LIKE(v, '^[+-]?[0-9]*[.]?[0-9]*(E[+-]?[0-9]+)?$') THEN
      RETURN NULL;
    END IF;
    IF NOT REGEXP_LIKE(v, '[0-9]') THEN
      RETURN NULL;
    END IF;

    pos := INSTR(v, 'E');
    IF pos > 0 THEN
      l_exp := TO_NUMBER(SUBSTR(v, pos + 1));
      v := SUBSTR(v, 1, pos - 1);
    END IF;

    IF SUBSTR(v, 1, 1) = '-' THEN
      l_sgn := -1;
      v := SUBSTR(v, 2);
    ELSIF SUBSTR(v, 1, 1) = '+' THEN
      v := SUBSTR(v, 2);
    END IF;

    pos := INSTR(v, '.');
    IF pos > 0 THEN
      l_int  := SUBSTR(v, 1, pos - 1);
      l_frac := SUBSTR(v, pos + 1, 15);
    ELSE
      l_int  := v;
      l_frac := NULL;
    END IF;

    l_res := TO_NUMBER(NVL(l_int, '0'));
    IF l_frac IS NOT NULL THEN
      l_res := l_res + TO_NUMBER(l_frac) / POWER(10, LENGTH(l_frac));
    END IF;
    RETURN l_sgn * l_res * POWER(10, l_exp);
  EXCEPTION
    WHEN OTHERS THEN
      RETURN NULL;
  END to_num;

  FUNCTION to_dt(p_text IN VARCHAR2) RETURN DATE IS
    v VARCHAR2(50);
  BEGIN
    v := UPPER(TRIM(p_text));
    IF v IS NULL THEN
      RETURN NULL;
    END IF;
    v := REPLACE(v, '-SEPT-', '-SEP-');

    -- format 1: 2006-06-02  (strict: 4 digits - 2 digits - 2 digits)
    IF REGEXP_LIKE(v, '^[0-9]{4}-[0-9]{2}-[0-9]{2}$') THEN
      RETURN TO_DATE(v, 'YYYY-MM-DD');
    END IF;

    -- format 2: 02-JUN-06  (day - month name - 2 digit year, read as 20yy)
    IF REGEXP_LIKE(v, '^[0-9]{1,2}-[A-Z]{3}-[0-9]{2}$') THEN
      v := REGEXP_REPLACE(v, '-([0-9]{2})$', '-20\1');
      RETURN TO_DATE(v, 'DD-MON-YYYY', 'NLS_DATE_LANGUAGE=ENGLISH');
    END IF;

    RETURN NULL;          -- anything else, e.g. DATE NOT CAPTURED
  EXCEPTION
    WHEN OTHERS THEN
      RETURN NULL;
  END to_dt;

  -- ---------------- reset ----------------
  PROCEDURE reset_data IS
  BEGIN
    DELETE FROM alerts;
    DELETE FROM price_forecasts;
    DELETE FROM shipments;
    DELETE FROM inflation_rates;
    DELETE FROM rejected_rows;
    DELETE FROM load_report;
    COMMIT;
  END reset_data;

  -- ---------------- lookup tables ----------------
  PROCEDURE load_lookups IS
  BEGIN
    INSERT INTO countries (country_name, country_code, region, income_group)
    SELECT TRIM(i.country_name), MIN(i.country_code), MIN(i.region), MIN(i.income_group)
      FROM stg_inflation i
     WHERE TRIM(i.country_name) IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM countries c
                        WHERE UPPER(c.country_name) = UPPER(TRIM(i.country_name)))
     GROUP BY TRIM(i.country_name);

    INSERT INTO countries (country_name)
    SELECT DISTINCT pkg_data_clean.clean_country(s.country)
      FROM stg_shipments s
     WHERE pkg_data_clean.clean_country(s.country) IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM countries c
                        WHERE UPPER(c.country_name) =
                              UPPER(pkg_data_clean.clean_country(s.country)));

    INSERT INTO vendors (vendor_name)
    SELECT DISTINCT TRIM(s.vendor)
      FROM stg_shipments s
     WHERE TRIM(s.vendor) IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM vendors v
                        WHERE UPPER(v.vendor_name) = UPPER(TRIM(s.vendor)));

    INSERT INTO manufacturing_sites (site_name)
    SELECT DISTINCT TRIM(s.manufacturing_site)
      FROM stg_shipments s
     WHERE TRIM(s.manufacturing_site) IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM manufacturing_sites m
                        WHERE UPPER(m.site_name) = UPPER(TRIM(s.manufacturing_site)));

    INSERT INTO products (group_code, item_description, molecule_test_type,
                          brand, dosage, dosage_form, sub_classification)
    SELECT MIN(TRIM(s.product_group)), TRIM(s.item_description),
           MIN(TRIM(s.molecule_test_type)), MIN(TRIM(s.brand)),
           TRIM(s.dosage), TRIM(s.dosage_form), MIN(TRIM(s.sub_classification))
      FROM stg_shipments s
     WHERE TRIM(s.item_description) IS NOT NULL
       AND TRIM(s.product_group) IN (SELECT group_code FROM product_groups)
       AND NOT EXISTS (SELECT 1 FROM products p
                        WHERE UPPER(p.item_description) = UPPER(TRIM(s.item_description))
                          AND NVL(UPPER(p.dosage), '~') = NVL(UPPER(TRIM(s.dosage)), '~')
                          AND NVL(UPPER(p.dosage_form), '~') =
                              NVL(UPPER(TRIM(s.dosage_form)), '~'))
     GROUP BY TRIM(s.item_description), TRIM(s.dosage), TRIM(s.dosage_form);

    COMMIT;
  END load_lookups;

  -- ---------------- inflation ----------------
  PROCEDURE load_inflation IS
    CURSOR c_stg IS SELECT * FROM stg_inflation;
    TYPE t_stg_tab IS TABLE OF stg_inflation%ROWTYPE;
    l_rows     t_stg_tab;

    a_cid      t_num_tab;
    a_yr       t_num_tab;
    a_pct      t_num_tab;

    m_country  t_map;
    l_load     NUMBER;
    l_read     NUMBER := 0;
    l_loaded   NUMBER := 0;
    l_rejected NUMBER := 0;
    r          stg_inflation%ROWTYPE;
    l_reason   VARCHAR2(400);
    l_cid      NUMBER;
    l_year     NUMBER;
    l_val      NUMBER;
    n          PLS_INTEGER;

    PROCEDURE flush_batch IS
      l_cnt  PLS_INTEGER;
      e_idx  t_int_tab;
      e_code t_int_tab;
    BEGIN
      IF a_cid.COUNT = 0 THEN
        RETURN;
      END IF;
      BEGIN
        FORALL i IN 1 .. a_cid.COUNT SAVE EXCEPTIONS
          INSERT INTO inflation_rates (country_id, year, inflation_pct)
          VALUES (a_cid(i), a_yr(i), a_pct(i));
        l_loaded := l_loaded + a_cid.COUNT;
      EXCEPTION
        WHEN e_bulk_errors THEN
          l_cnt := SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. l_cnt LOOP
            e_idx(j)  := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            e_code(j) := SQL%BULK_EXCEPTIONS(j).ERROR_CODE;
          END LOOP;
          l_loaded := l_loaded + a_cid.COUNT - l_cnt;
          FOR j IN 1 .. l_cnt LOOP
            log_reject(l_load, 'INFLATION',
                       'country_id=' || a_cid(e_idx(j)) || ' year=' || a_yr(e_idx(j)),
                       'Database refused the row: ' || SQLERRM(-e_code(j)), NULL);
            l_rejected := l_rejected + 1;
          END LOOP;
      END;
      a_cid.DELETE;
      a_yr.DELETE;
      a_pct.DELETE;
    END flush_batch;

  BEGIN
    l_load := start_load('INFLATION');

    FOR x IN (SELECT country_id, UPPER(country_name) AS k FROM countries) LOOP
      m_country(x.k) := x.country_id;
    END LOOP;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO l_rows LIMIT 1000;
      EXIT WHEN l_rows.COUNT = 0;
      l_read := l_read + l_rows.COUNT;

      FOR k IN 1 .. l_rows.COUNT LOOP
        r := l_rows(k);
        l_reason := NULL;

        l_cid  := get_id(m_country, UPPER(TRIM(r.country_name)));
        l_year := to_num(r.year);
        l_val  := to_num(r.value);

        IF l_cid IS NULL THEN
          l_reason := 'Country not found in countries table';
        ELSIF l_year IS NULL OR l_year <> TRUNC(l_year)
              OR l_year < 1960 OR l_year > 2100 THEN
          l_reason := 'Year missing or out of range 1960-2100';
        ELSIF l_val IS NULL THEN
          l_reason := 'Inflation value missing or not a number';
        END IF;

        IF l_reason IS NOT NULL THEN
          log_reject(l_load, 'INFLATION', r.country_name || '/' || r.year, l_reason,
                     r.country_name || '|' || r.country_code || '|' || r.year || '|' || r.value);
          l_rejected := l_rejected + 1;
        ELSE
          n := a_cid.COUNT + 1;
          a_cid(n) := l_cid;
          a_yr(n)  := l_year;
          a_pct(n) := l_val;
        END IF;
      END LOOP;

      flush_batch;
    END LOOP;
    CLOSE c_stg;

    finish_load(l_load, l_read, l_loaded, l_rejected);
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20101,
        'Inflation load failed and was rolled back: ' || SQLERRM);
  END load_inflation;

  -- ---------------- shipments ----------------
  PROCEDURE load_shipments IS
    -- dup_rank > 1 marks an exact copy (all columns except id) of an earlier row
    CURSOR c_stg IS
      SELECT s.*,
             ROW_NUMBER() OVER (PARTITION BY s.project_code,
                                  s.pq_no,
                                  s.po_so_no,
                                  s.asn_dn_no,
                                  s.country,
                                  s.managed_by,
                                  s.fulfill_via,
                                  s.vendor_inco_term,
                                  s.shipment_mode,
                                  s.pq_first_sent_to_client_date,
                                  s.po_sent_to_vendor_date,
                                  s.scheduled_delivery_date,
                                  s.delivered_to_client_date,
                                  s.delivery_recorded_date,
                                  s.product_group,
                                  s.sub_classification,
                                  s.vendor,
                                  s.item_description,
                                  s.molecule_test_type,
                                  s.brand,
                                  s.dosage,
                                  s.dosage_form,
                                  s.unit_of_measure_per_pack,
                                  s.line_item_quantity,
                                  s.line_item_value,
                                  s.pack_price,
                                  s.unit_price,
                                  s.manufacturing_site,
                                  s.first_line_designation,
                                  s.weight_kilograms,
                                  s.freight_cost_usd,
                                  s.line_item_insurance_usd
                                ORDER BY pkg_data_clean.to_num(s.id)) AS dup_rank,
             FIRST_VALUE(s.id) OVER (PARTITION BY s.project_code,
                                  s.pq_no,
                                  s.po_so_no,
                                  s.asn_dn_no,
                                  s.country,
                                  s.managed_by,
                                  s.fulfill_via,
                                  s.vendor_inco_term,
                                  s.shipment_mode,
                                  s.pq_first_sent_to_client_date,
                                  s.po_sent_to_vendor_date,
                                  s.scheduled_delivery_date,
                                  s.delivered_to_client_date,
                                  s.delivery_recorded_date,
                                  s.product_group,
                                  s.sub_classification,
                                  s.vendor,
                                  s.item_description,
                                  s.molecule_test_type,
                                  s.brand,
                                  s.dosage,
                                  s.dosage_form,
                                  s.unit_of_measure_per_pack,
                                  s.line_item_quantity,
                                  s.line_item_value,
                                  s.pack_price,
                                  s.unit_price,
                                  s.manufacturing_site,
                                  s.first_line_designation,
                                  s.weight_kilograms,
                                  s.freight_cost_usd,
                                  s.line_item_insurance_usd
                                ORDER BY pkg_data_clean.to_num(s.id)) AS first_id
        FROM stg_shipments s;
    TYPE t_stg_tab IS TABLE OF c_stg%ROWTYPE;
    l_rows     t_stg_tab;

    TYPE t_ship_tab IS TABLE OF shipments%ROWTYPE INDEX BY PLS_INTEGER;
    l_good     t_ship_tab;

    m_country  t_map;
    m_vendor   t_map;
    m_site     t_map;
    m_prod     t_map;

    l_load     NUMBER;
    l_read     NUMBER := 0;
    l_loaded   NUMBER := 0;
    l_rejected NUMBER := 0;

    r          c_stg%ROWTYPE;
    rec        shipments%ROWTYPE;
    l_empty    shipments%ROWTYPE;
    l_reason   VARCHAR2(400);
    l_id       NUMBER;
    l_qty      NUMBER;
    l_price    NUMBER;
    l_sched    DATE;
    l_deliv    DATE;
    l_mode     VARCHAR2(100);
    l_num      NUMBER;
    l_orig     VARCHAR2(4000);
    m_med      t_map;
    l_med      NUMBER;
    l_med_freight NUMBER;
    l_flag     VARCHAR2(200);
    n          PLS_INTEGER;

    PROCEDURE add_flag(p_flags IN OUT VARCHAR2, p_new IN VARCHAR2) IS
    BEGIN
      IF p_flags IS NULL THEN
        p_flags := p_new;
      ELSE
        p_flags := p_flags || ',' || p_new;
      END IF;
    END add_flag;

    PROCEDURE flush_batch IS
      l_cnt  PLS_INTEGER;
      e_idx  t_int_tab;
      e_code t_int_tab;
    BEGIN
      IF l_good.COUNT = 0 THEN
        RETURN;
      END IF;
      BEGIN
        FORALL i IN 1 .. l_good.COUNT SAVE EXCEPTIONS
          INSERT INTO shipments VALUES l_good(i);
        l_loaded := l_loaded + l_good.COUNT;
      EXCEPTION
        WHEN e_bulk_errors THEN
          l_cnt := SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. l_cnt LOOP
            e_idx(j)  := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            e_code(j) := SQL%BULK_EXCEPTIONS(j).ERROR_CODE;
          END LOOP;
          l_loaded := l_loaded + l_good.COUNT - l_cnt;
          FOR j IN 1 .. l_cnt LOOP
            log_reject(l_load, 'SHIPMENTS', TO_CHAR(l_good(e_idx(j)).shipment_id),
                       'Database refused the row: ' || SQLERRM(-e_code(j)), NULL);
            l_rejected := l_rejected + 1;
          END LOOP;
      END;
      l_good.DELETE;
    END flush_batch;

  BEGIN
    l_load := start_load('SHIPMENTS');

    FOR x IN (SELECT country_id, UPPER(country_name) AS k FROM countries) LOOP
      m_country(x.k) := x.country_id;
    END LOOP;
    FOR x IN (SELECT vendor_id, UPPER(vendor_name) AS k FROM vendors) LOOP
      m_vendor(x.k) := x.vendor_id;
    END LOOP;
    FOR x IN (SELECT site_id, UPPER(site_name) AS k FROM manufacturing_sites) LOOP
      m_site(x.k) := x.site_id;
    END LOOP;
    FOR x IN (SELECT product_id, item_description, dosage, dosage_form FROM products) LOOP
      m_prod(product_key(x.item_description, x.dosage, x.dosage_form)) := x.product_id;
    END LOOP;

    -- medians used to FLAG outliers (the rows are still loaded)
    FOR x IN (SELECT UPPER(TRIM(item_description)) AS k,
                     MEDIAN(pkg_data_clean.to_num(unit_price)) AS m
                FROM stg_shipments
               WHERE TRIM(item_description) IS NOT NULL
                 AND pkg_data_clean.to_num(unit_price) > 0
               GROUP BY UPPER(TRIM(item_description))) LOOP
      m_med(x.k) := x.m;
    END LOOP;
    SELECT MEDIAN(pkg_data_clean.to_num(freight_cost_usd)) INTO l_med_freight
      FROM stg_shipments
     WHERE pkg_data_clean.to_num(freight_cost_usd) >= 0;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO l_rows LIMIT 1000;
      EXIT WHEN l_rows.COUNT = 0;
      l_read := l_read + l_rows.COUNT;

      FOR k IN 1 .. l_rows.COUNT LOOP
        r := l_rows(k);
        rec := l_empty;
        l_reason := NULL;
        l_orig := r.id || '|' || r.country || '|' || r.vendor || '|' ||
                  r.product_group || '|' || r.item_description || '|' ||
                  r.shipment_mode || '|' || r.scheduled_delivery_date || '|' ||
                  r.delivered_to_client_date || '|' || r.line_item_quantity || '|' ||
                  r.unit_price || '|' || r.freight_cost_usd;

        l_id    := to_num(r.id);
        l_price := to_num(r.unit_price);
        l_qty   := to_num(r.line_item_quantity);
        l_sched := to_dt(r.scheduled_delivery_date);
        l_deliv := to_dt(r.delivered_to_client_date);
        l_mode  := TRIM(r.shipment_mode);

        rec.country_id := get_id(m_country, UPPER(clean_country(r.country)));
        rec.vendor_id  := get_id(m_vendor, UPPER(TRIM(r.vendor)));
        rec.site_id    := get_id(m_site, UPPER(TRIM(r.manufacturing_site)));
        rec.product_id := get_id(m_prod,
                                 product_key(r.item_description, r.dosage, r.dosage_form));

        IF l_id IS NULL OR l_id <> TRUNC(l_id) OR l_id <= 0 THEN
          l_reason := 'Invalid shipment id';
        ELSIF l_price IS NULL OR l_price <= 0 THEN
          l_reason := 'Unit price must be greater than 0';
        ELSIF l_qty IS NULL OR l_qty <= 0 OR l_qty <> TRUNC(l_qty) THEN
          l_reason := 'Quantity must be a positive whole number';
        ELSIF l_sched IS NULL THEN
          l_reason := 'Scheduled delivery date missing or invalid';
        ELSIF l_mode IS NOT NULL
              AND l_mode NOT IN ('Air', 'Air Charter', 'Ocean', 'Truck') THEN
          l_reason := 'Invalid shipment mode';
        ELSIF rec.country_id IS NULL THEN
          l_reason := 'Country not found';
        ELSIF rec.vendor_id IS NULL THEN
          l_reason := 'Vendor missing or not found';
        ELSIF rec.product_id IS NULL THEN
          l_reason := 'Product not found or unknown product group';
        ELSIF r.dup_rank > 1 THEN
          l_reason := 'Duplicate of shipment ' || r.first_id;
        END IF;

        IF l_reason IS NOT NULL THEN
          log_reject(l_load, 'SHIPMENTS', r.id, l_reason, l_orig);
          l_rejected := l_rejected + 1;
        ELSE
          rec.shipment_id      := l_id;
          rec.project_code     := SUBSTR(TRIM(r.project_code), 1, 50);
          rec.po_so_no         := SUBSTR(TRIM(r.po_so_no), 1, 50);
          rec.asn_dn_no        := SUBSTR(TRIM(r.asn_dn_no), 1, 50);
          rec.shipment_mode    := l_mode;
          rec.fulfill_via      := SUBSTR(TRIM(r.fulfill_via), 1, 20);
          rec.vendor_inco_term := SUBSTR(TRIM(r.vendor_inco_term), 1, 30);
          rec.scheduled_date   := l_sched;
          rec.delivered_date   := l_deliv;
          rec.quantity         := l_qty;
          rec.unit_price       := l_price;

          IF l_deliv IS NULL THEN
            rec.status := 'PENDING';
          ELSIF l_deliv > l_sched THEN
            rec.status     := 'DELAYED';
            rec.delay_days := l_deliv - l_sched;
          ELSE
            rec.status     := 'DELIVERED';
            rec.delay_days := 0;
          END IF;

          l_num := to_num(r.pack_price);
          IF l_num IS NOT NULL AND l_num > 0 THEN
            rec.pack_price := l_num;
          END IF;

          l_num := to_num(r.line_item_value);
          IF l_num IS NOT NULL AND l_num > 0 THEN
            rec.line_value := l_num;
          END IF;

          l_num := to_num(r.freight_cost_usd);
          IF l_num IS NOT NULL AND l_num >= 0 THEN
            rec.freight_cost_usd := l_num;
          ELSE
            rec.freight_note := SUBSTR(TRIM(r.freight_cost_usd), 1, 100);
          END IF;

          l_num := to_num(r.weight_kilograms);
          IF l_num IS NOT NULL AND l_num >= 0 THEN
            rec.weight_kg := l_num;
          END IF;

          l_num := to_num(r.line_item_insurance_usd);
          IF l_num IS NOT NULL AND l_num >= 0 THEN
            rec.insurance_usd := l_num;
          END IF;

          -- FLAG rule: load the row but mark it with a warning
          l_flag := NULL;
          l_med := get_id(m_med, UPPER(TRIM(r.item_description)));
          IF l_med IS NOT NULL AND l_price > 5 * l_med THEN
            add_flag(l_flag, 'PRICE_OUTLIER');
          END IF;
          IF l_med_freight IS NOT NULL AND rec.freight_cost_usd IS NOT NULL
             AND rec.freight_cost_usd > 20 * l_med_freight THEN
            add_flag(l_flag, 'FREIGHT_OUTLIER');
          END IF;
          IF l_deliv IS NOT NULL AND ABS(l_deliv - l_sched) > 180 THEN
            add_flag(l_flag, 'DATE_GAP_OVER_180');
          END IF;
          rec.quality_flag := l_flag;

          rec.created_at := SYSDATE;

          n := l_good.COUNT + 1;
          l_good(n) := rec;
        END IF;
      END LOOP;

      flush_batch;
    END LOOP;
    CLOSE c_stg;

    finish_load(l_load, l_read, l_loaded, l_rejected);
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20100,
        'Shipment load failed and was rolled back: ' || SQLERRM);
  END load_shipments;

  -- ---------------- report ----------------
  PROCEDURE print_report IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('===== LOAD REPORT =====');
    FOR x IN (SELECT source_name, rows_read, rows_loaded, rows_rejected
                FROM load_report ORDER BY load_id) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(x.source_name, 12) ||
                           ' read=' || x.rows_read ||
                           '  loaded=' || x.rows_loaded ||
                           '  rejected=' || x.rows_rejected);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('----- rejected rows by reason -----');
    FOR y IN (SELECT source_name, reason, COUNT(*) AS total
                FROM rejected_rows
               GROUP BY source_name, reason
               ORDER BY source_name, total DESC) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(y.source_name, 12) || RPAD(y.reason, 55) || y.total);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('----- loaded with a warning flag -----');
    FOR z IN (SELECT 'PRICE_OUTLIER' AS tag, COUNT(*) AS total FROM shipments
               WHERE quality_flag LIKE '%PRICE_OUTLIER%'
              UNION ALL
              SELECT 'FREIGHT_OUTLIER', COUNT(*) FROM shipments
               WHERE quality_flag LIKE '%FREIGHT_OUTLIER%'
              UNION ALL
              SELECT 'DATE_GAP_OVER_180', COUNT(*) FROM shipments
               WHERE quality_flag LIKE '%DATE_GAP_OVER_180%') LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(z.tag, 20) || z.total);
    END LOOP;
  END print_report;

  -- ---------------- run everything ----------------
  PROCEDURE run_all IS
  BEGIN
    reset_data;
    load_lookups;
    load_inflation;
    load_shipments;
    print_report;
  END run_all;

END pkg_data_clean;
/

SHOW ERRORS PACKAGE BODY pkg_data_clean
