-- =====================================================================
-- File 03: CLEAN + LOAD with PL/SQL  (staging stg_wpdx -> water_point)
--
-- How it works:
--   1. seed_lookups  : fills district, subcounty, data_source, water_tech
--   2. load_maps     : keeps lookup IDs in memory (fast, no per-row queries)
--   3. run_load      : reads staging in batches (BULK COLLECT ... LIMIT),
--                      checks every row, then writes the batch with FORALL:
--                        good rows -> water_point
--                        bad rows  -> load_reject (with the reason + raw row)
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_wpdx_load AS
  e_load_failed EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_load_failed, -20001);

  FUNCTION  clean_source(p_src VARCHAR2) RETURN VARCHAR2;
  PROCEDURE run_load(p_sample_pct NUMBER DEFAULT 100);  -- 1..100 = % of rows to load
  PROCEDURE print_report(p_run_id NUMBER);
  PROCEDURE reset_load;   -- DEVELOPMENT ONLY: empties what the loader filled
END pkg_wpdx_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_wpdx_load AS

  c_batch CONSTANT PLS_INTEGER := 5000;

  -- lookup maps: name -> id, kept in memory during the load
  TYPE t_id_map IS TABLE OF NUMBER INDEX BY VARCHAR2(300);
  g_subcounty t_id_map;
  g_source    t_id_map;
  g_tech      t_id_map;

  -- counters for values we corrected (rows kept)
  g_fix_year     PLS_INTEGER := 0;
  g_fix_pop      PLS_INTEGER := 0;
  g_fix_pressure PLS_INTEGER := 0;

  -- The HXL tag row (lat_deg = '#geo+lat') is excluded here. The IS NULL branch
  -- makes sure rows with a missing latitude are NOT silently dropped: they must
  -- reach the validation and be rejected with a reason.
  -- p_pct picks a repeatable sample: ORA_HASH(wpdx_id) gives each water point a
  -- fixed bucket 0..99, so p_pct = 15 always selects the same ~15% of rows
  -- (and the two copies of a duplicated id are always selected together).
  CURSOR c_stg(p_pct NUMBER) IS
    SELECT s.*,
           ROW_NUMBER() OVER (PARTITION BY s.wpdx_id
                              ORDER BY s.report_date DESC) AS rn
    FROM   stg_wpdx s
    WHERE  (s.lat_deg IS NULL OR s.lat_deg NOT LIKE '#%')
      AND  (s.wpdx_id IS NULL OR ORA_HASH(s.wpdx_id, 99) < p_pct);

  TYPE t_stg IS TABLE OF c_stg%ROWTYPE;
  TYPE t_wp  IS TABLE OF water_point%ROWTYPE;
  TYPE t_vc  IS TABLE OF VARCHAR2(4000);

  -------------------------------------------------------------------
  -- helpers
  -------------------------------------------------------------------
  -- trims, removes stray CR/LF, turns '', 'NaN', 'NULL' into NULL
  FUNCTION txt(p VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(4000) := TRIM(REPLACE(REPLACE(p, CHR(13)), CHR(10)));
  BEGIN
    RETURN CASE WHEN v IS NULL OR UPPER(v) IN ('NAN','NULL') THEN NULL ELSE v END;
  END txt;

  -- safe text -> number: returns NULL instead of raising an error.
  -- Some coordinates have 17-20 decimals (floating-point noise such as
  -- 0.17419899999999996). The format model below allows at most 16 decimals,
  -- so plain numbers with more than 15 decimals are cut to 15 first
  -- (15 decimals is far more precision than a GPS point needs).
  FUNCTION to_num(p VARCHAR2) RETURN NUMBER IS
    v VARCHAR2(4000) := txt(p);
  BEGIN
    v := REGEXP_REPLACE(v, '^(-?[0-9]+\.[0-9]{15})[0-9]+$', '\1');
    RETURN TO_NUMBER(v, '99999999999999999999D9999999999999999',
                     'NLS_NUMERIC_CHARACTERS=''.,''');
  EXCEPTION WHEN OTHERS THEN
    RETURN NULL;
  END to_num;

  FUNCTION clean_source(p_src VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(400) := TRIM(REGEXP_REPLACE(txt(p_src), '\s+', ' '));
  BEGIN
    RETURN CASE UPPER(v)
             WHEN 'WATER FOR PEOPLE'         THEN 'Water for People'
             WHEN 'THE WATER TRUST UGANDA'   THEN 'The Water Trust'
             WHEN 'WATERAID UK'              THEN 'WaterAid'
             WHEN 'YOUTHMAPPERS GULU'        THEN 'YouthMappers Gulu Chapter'
             WHEN 'LIFELINE'                 THEN 'International Lifeline Fund'
             ELSE v
           END;
  END clean_source;

  -------------------------------------------------------------------
  -- lookups
  -------------------------------------------------------------------
  PROCEDURE seed_lookups IS
  BEGIN
    INSERT INTO district (district_name, region_name)
    SELECT TRIM(clean_adm2), MAX(TRIM(clean_adm1))
    FROM   stg_wpdx
    WHERE  clean_adm2 IS NOT NULL AND clean_adm2 NOT LIKE '#%'
      AND  TRIM(clean_adm2) NOT IN (SELECT district_name FROM district)
    GROUP  BY TRIM(clean_adm2);

    INSERT INTO subcounty (subcounty_name, district_id)
    SELECT DISTINCT TRIM(s.clean_adm3), d.district_id
    FROM   stg_wpdx s
    JOIN   district d ON d.district_name = TRIM(s.clean_adm2)
    WHERE  s.clean_adm3 IS NOT NULL AND s.clean_adm3 NOT LIKE '#%'
      AND  NOT EXISTS (SELECT 1 FROM subcounty x
                       WHERE  x.district_id = d.district_id
                       AND    x.subcounty_name = TRIM(s.clean_adm3));

    INSERT INTO data_source (source_name)
    SELECT DISTINCT pkg_wpdx_load.clean_source(source)
    FROM   stg_wpdx
    WHERE  source IS NOT NULL AND source NOT LIKE '#%'
      AND  pkg_wpdx_load.clean_source(source) NOT IN
           (SELECT source_name FROM data_source);

    INSERT INTO water_tech (tech_name)
    SELECT DISTINCT TRIM(water_tech_category)
    FROM   stg_wpdx
    WHERE  water_tech_category IS NOT NULL AND water_tech_category NOT LIKE '#%'
      AND  TRIM(water_tech_category) NOT IN (SELECT tech_name FROM water_tech);
  END seed_lookups;

  PROCEDURE load_maps IS
  BEGIN
    g_subcounty.DELETE; g_source.DELETE; g_tech.DELETE;
    FOR r IN (SELECT sc.subcounty_id, sc.subcounty_name, d.district_name
              FROM   subcounty sc JOIN district d ON d.district_id = sc.district_id) LOOP
      g_subcounty(r.district_name || '|' || r.subcounty_name) := r.subcounty_id;
    END LOOP;
    FOR r IN (SELECT source_id, source_name FROM data_source) LOOP
      g_source(r.source_name) := r.source_id;
    END LOOP;
    FOR r IN (SELECT tech_id, tech_name FROM water_tech) LOOP
      g_tech(r.tech_name) := r.tech_id;
    END LOOP;
  END load_maps;

  -------------------------------------------------------------------
  -- main load
  -------------------------------------------------------------------
  PROCEDURE run_load(p_sample_pct NUMBER DEFAULT 100) IS
    v_run_id   load_run.run_id%TYPE;
    l_rows     t_stg;
    l_wp       t_wp;
    l_rej_id   t_vc;
    l_rej_why  t_vc;
    l_rej_raw  t_vc;
    v_wp       water_point%ROWTYPE;
    v_empty    water_point%ROWTYPE;
    v_reason   VARCHAR2(300);
    v_status   VARCHAR2(100);
    v_lat      NUMBER;
    v_lon      NUMBER;
    v_date     DATE;
    v_year     NUMBER;
    v_pop      NUMBER;
    v_press    NUMBER;
    v_key      VARCHAR2(300);
    v_read     PLS_INTEGER := 0;
    v_loaded   PLS_INTEGER := 0;
    v_rejected PLS_INTEGER := 0;
  BEGIN
    IF p_sample_pct IS NULL OR p_sample_pct < 1 OR p_sample_pct > 100 THEN
      RAISE_APPLICATION_ERROR(-20003, 'p_sample_pct must be between 1 and 100');
    END IF;

    g_fix_year := 0; g_fix_pop := 0; g_fix_pressure := 0;

    INSERT INTO load_run (rows_read) VALUES (0) RETURNING run_id INTO v_run_id;

    seed_lookups;
    load_maps;

    OPEN c_stg(p_sample_pct);
    LOOP
      FETCH c_stg BULK COLLECT INTO l_rows LIMIT c_batch;
      EXIT WHEN l_rows.COUNT = 0;

      l_wp := t_wp(); l_rej_id := t_vc(); l_rej_why := t_vc(); l_rej_raw := t_vc();

      FOR i IN 1 .. l_rows.COUNT LOOP
        v_reason := NULL;
        v_wp     := v_empty;
        v_status := txt(l_rows(i).status_clean);
        v_lat    := to_num(l_rows(i).lat_deg);
        v_lon    := to_num(l_rows(i).lon_deg);
        v_date   := NULL;
        BEGIN
          v_date := TO_DATE(SUBSTR(txt(l_rows(i).report_date), 1, 10), 'YYYY-MM-DD');
        EXCEPTION WHEN OTHERS THEN
          v_date := NULL;
        END;

        ------------- VALIDATION: first failing rule wins -------------
        IF txt(l_rows(i).wpdx_id) IS NULL THEN
          v_reason := 'Missing wpdx_id';
        ELSIF l_rows(i).rn > 1 THEN
          v_reason := 'Duplicate wpdx_id in source file';
        ELSIF v_lat IS NULL OR v_lon IS NULL THEN
          v_reason := 'Missing or non-numeric coordinates';
        ELSIF v_lat NOT BETWEEN -1.5 AND 4.0 OR v_lon NOT BETWEEN 29.5 AND 35.1 THEN
          v_reason := 'Coordinates outside Uganda';
        ELSIF v_date IS NULL THEN
          v_reason := 'Invalid or missing report_date';
        ELSIF v_status IS NULL OR v_status NOT IN
              ('Functional', 'Functional, needs repair', 'Functional, not in use',
               'Non-Functional', 'Non-Functional, dry season',
               'Abandoned/Decommissioned') THEN
          v_reason := 'Unknown or missing status: ' || SUBSTR(NVL(v_status, 'NULL'), 1, 60);
        END IF;

        IF v_reason IS NOT NULL THEN
          ------------- REJECT: keep the row and the reason -------------
          l_rej_id.EXTEND;  l_rej_id(l_rej_id.LAST)   := SUBSTR(l_rows(i).wpdx_id, 1, 30);
          l_rej_why.EXTEND; l_rej_why(l_rej_why.LAST) := v_reason;
          l_rej_raw.EXTEND; l_rej_raw(l_rej_raw.LAST) :=
            SUBSTR(l_rows(i).wpdx_id || '|' || l_rows(i).lat_deg || '|' || l_rows(i).lon_deg
                   || '|' || l_rows(i).report_date || '|' || l_rows(i).status_clean
                   || '|' || l_rows(i).source || '|' || l_rows(i).clean_adm2
                   || '|' || l_rows(i).clean_adm3, 1, 4000);
        ELSE
          ------------- CLEAN: build the row for water_point -------------
          v_wp.wpdx_id  := txt(l_rows(i).wpdx_id);
          v_wp.lat_deg  := v_lat;
          v_wp.lon_deg  := v_lon;

          v_key := txt(l_rows(i).clean_adm2) || '|' || txt(l_rows(i).clean_adm3);
          IF g_subcounty.EXISTS(v_key) THEN v_wp.subcounty_id := g_subcounty(v_key); END IF;

          v_wp.parish_name := SUBSTR(txt(l_rows(i).clean_adm4), 1, 100);

          v_key := clean_source(l_rows(i).source);
          IF v_key IS NOT NULL AND g_source.EXISTS(v_key) THEN
            v_wp.source_id := g_source(v_key);
          END IF;

          v_key := txt(l_rows(i).water_tech_category);
          IF v_key IS NOT NULL AND g_tech.EXISTS(v_key) THEN
            v_wp.tech_id := g_tech(v_key);
          END IF;

          v_wp.management_type  := SUBSTR(txt(l_rows(i).management_clean), 1, 60);
          v_wp.water_source_cat := SUBSTR(txt(l_rows(i).water_source_category), 1, 60);

          -- install_year: impossible values become NULL (row is kept)
          v_year := to_num(l_rows(i).install_year);
          IF v_year IS NOT NULL
             AND (v_year < 1950 OR v_year > EXTRACT(YEAR FROM v_date)
                  OR v_year <> TRUNC(v_year)) THEN
            g_fix_year := g_fix_year + 1;
            v_year := NULL;
          END IF;
          v_wp.install_year := v_year;

          v_wp.installer    := INITCAP(SUBSTR(txt(l_rows(i).installer), 1, 200));
          v_wp.report_date  := v_date;
          v_wp.current_status := v_status;

          -- population 0 means "unknown" here
          v_pop := to_num(l_rows(i).local_population);
          IF v_pop = 0 THEN
            g_fix_pop := g_fix_pop + 1;
            v_pop := NULL;
          END IF;
          v_wp.local_population    := v_pop;
          v_wp.assigned_population := to_num(l_rows(i).assigned_population);

          -- pressure outliers become NULL
          v_press := to_num(l_rows(i).pressure);
          IF v_press IS NOT NULL AND (v_press > 100 OR v_press < 0) THEN
            g_fix_pressure := g_fix_pressure + 1;
            v_press := NULL;
          END IF;
          v_wp.pressure := v_press;

          v_wp.is_urban := CASE UPPER(txt(l_rows(i).is_urban))
                             WHEN 'TRUE'  THEN 'Y'
                             WHEN 'FALSE' THEN 'N'
                           END;
          v_wp.last_updated := SYSDATE;

          l_wp.EXTEND;
          l_wp(l_wp.LAST) := v_wp;
        END IF;
      END LOOP;

      ------------- WRITE the batch: one round trip each (FORALL) -------------
      IF l_wp.COUNT > 0 THEN
        FORALL i IN 1 .. l_wp.COUNT
          INSERT INTO water_point VALUES l_wp(i);
      END IF;

      IF l_rej_id.COUNT > 0 THEN
        FORALL i IN 1 .. l_rej_id.COUNT
          INSERT INTO load_reject (run_id, wpdx_id, reject_reason, raw_data)
          VALUES (v_run_id, l_rej_id(i), l_rej_why(i), l_rej_raw(i));
      END IF;

      v_read     := v_read     + l_rows.COUNT;
      v_loaded   := v_loaded   + l_wp.COUNT;
      v_rejected := v_rejected + l_rej_id.COUNT;
    END LOOP;
    CLOSE c_stg;

    UPDATE load_run
    SET    finished_at = SYSTIMESTAMP, rows_read = v_read,
           rows_loaded = v_loaded, rows_rejected = v_rejected
    WHERE  run_id = v_run_id;
    COMMIT;

    print_report(v_run_id);
    DBMS_OUTPUT.PUT_LINE('Sample loaded: ' || p_sample_pct || '% of staging rows');
    DBMS_OUTPUT.PUT_LINE('Values corrected (rows kept):');
    DBMS_OUTPUT.PUT_LINE(RPAD('  install_year set to NULL', 45) || LPAD(g_fix_year, 8));
    DBMS_OUTPUT.PUT_LINE(RPAD('  local_population 0 set to NULL', 45) || LPAD(g_fix_pop, 8));
    DBMS_OUTPUT.PUT_LINE(RPAD('  pressure outlier set to NULL', 45) || LPAD(g_fix_pressure, 8));
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20001, 'Load failed and was rolled back: ' || SQLERRM);
  END run_load;

  -------------------------------------------------------------------
  PROCEDURE print_report(p_run_id NUMBER) IS
    r load_run%ROWTYPE;
  BEGIN
    SELECT * INTO r FROM load_run WHERE run_id = p_run_id;
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 53, '='));
    DBMS_OUTPUT.PUT_LINE('LOAD REPORT, run ' || r.run_id);
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 53, '='));
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows read from staging', 45)  || LPAD(r.rows_read, 8));
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows loaded into water_point', 45) || LPAD(r.rows_loaded, 8));
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows rejected (see load_reject)', 45) || LPAD(r.rows_rejected, 8));
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 53, '-'));
    DBMS_OUTPUT.PUT_LINE('Rejections by reason:');
    FOR x IN (SELECT reject_reason, COUNT(*) n
              FROM   load_reject WHERE run_id = p_run_id
              GROUP  BY reject_reason ORDER BY n DESC) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD('  ' || x.reject_reason, 45) || LPAD(x.n, 8));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 53, '-'));
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20002, 'No load run with id ' || p_run_id);
  END print_report;

  -------------------------------------------------------------------
  PROCEDURE reset_load IS
  BEGIN
    DELETE FROM load_reject;
    DELETE FROM load_run;
    DELETE FROM water_point;
    COMMIT;
  END reset_load;

END pkg_wpdx_load;
/

