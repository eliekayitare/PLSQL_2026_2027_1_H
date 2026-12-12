-- geo: raw files -> staging tables -> cleaned divisions, with every rejected
-- row kept beside the reason it was rejected.

-- External tables read the CSV files in place (directory UMUGANDA_DATA).
CREATE TABLE ext_village (
  line_no  NUMBER,
  province VARCHAR2(200),
  district VARCHAR2(200),
  sector   VARCHAR2(200),
  cell     VARCHAR2(200),
  village  VARCHAR2(200)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY umuganda_data
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8
    SKIP 1
    LOGFILE umuganda_log:'ext_village.log'
    BADFILE umuganda_log:'ext_village.bad'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
    (line_no RECNUM, province CHAR(200), district CHAR(200), sector CHAR(200),
     cell CHAR(200), village CHAR(200))
  )
  LOCATION ('villages.csv')
)
REJECT LIMIT UNLIMITED;

CREATE TABLE ext_place (
  line_no  NUMBER,
  osm_id   VARCHAR2(40),
  name     VARCHAR2(200),
  name_rw  VARCHAR2(200),
  place    VARCHAR2(40),
  province VARCHAR2(100),
  district VARCHAR2(100),
  sector   VARCHAR2(100),
  lon      VARCHAR2(40),
  lat      VARCHAR2(40)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY umuganda_data
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8
    SKIP 1
    LOGFILE umuganda_log:'ext_place.log'
    BADFILE umuganda_log:'ext_place.bad'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
    (line_no RECNUM, osm_id CHAR(40), name CHAR(200), name_rw CHAR(200), place CHAR(40),
     province CHAR(100), district CHAR(100), sector CHAR(100), lon CHAR(40), lat CHAR(40))
  )
  LOCATION ('places.csv')
)
REJECT LIMIT UNLIMITED;

-- Staging copies: raw text as read, plus the cleaned values and a verdict.
CREATE TABLE stg_village (
  line_no     NUMBER PRIMARY KEY,
  raw_text    VARCHAR2(1000) NOT NULL,
  province    VARCHAR2(200),
  district    VARCHAR2(200),
  sector      VARCHAR2(200),
  cell        VARCHAR2(200),
  village     VARCHAR2(200),
  verdict     VARCHAR2(10) DEFAULT 'PENDING' NOT NULL
              CONSTRAINT stg_village_verdict_ck CHECK (verdict IN ('PENDING', 'ACCEPTED', 'REJECTED'))
);

CREATE TABLE stg_place (
  line_no     NUMBER PRIMARY KEY,
  raw_text    VARCHAR2(1000) NOT NULL,
  osm_id      VARCHAR2(40),
  name        VARCHAR2(200),
  place       VARCHAR2(40),
  district    VARCHAR2(100),
  sector      VARCHAR2(100),
  lon         NUMBER,
  lat         NUMBER,
  village_id  NUMBER,
  verdict     VARCHAR2(10) DEFAULT 'PENDING' NOT NULL
              CONSTRAINT stg_place_verdict_ck CHECK (verdict IN ('PENDING', 'ACCEPTED', 'REJECTED'))
);

CREATE TABLE stg_reject (
  reject_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  source      VARCHAR2(20) NOT NULL CONSTRAINT stg_reject_source_ck CHECK (source IN ('VILLAGES', 'PLACES')),
  line_no     NUMBER NOT NULL,
  raw_text    VARCHAR2(1000) NOT NULL,
  reason      VARCHAR2(300) NOT NULL,
  rejected_at TIMESTAMP WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT stg_reject_uk UNIQUE (source, line_no)
);

-- Values the cleaning changed but kept (as opposed to rejected rows).
CREATE TABLE stg_correction (
  correction_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  source    VARCHAR2(20) NOT NULL,
  line_no   NUMBER NOT NULL,
  field     VARCHAR2(20) NOT NULL,
  old_value VARCHAR2(200),
  new_value VARCHAR2(200),
  reason    VARCHAR2(300) NOT NULL
);

-- Comparison keys for every village, rebuilt before places are matched.
CREATE TABLE stg_village_key (
  village_id   NUMBER PRIMARY KEY,
  district_key VARCHAR2(200) NOT NULL,
  sector_key   VARCHAR2(200) NOT NULL,
  village_key  VARCHAR2(200) NOT NULL
);
CREATE INDEX stg_village_key_ix ON stg_village_key (district_key, sector_key, village_key);

CREATE OR REPLACE PACKAGE geo_pkg AS
  -- Trims, collapses inner spaces and drops control characters.
  FUNCTION clean_name(p_text VARCHAR2) RETURN VARCHAR2 DETERMINISTIC;
  -- Upper-case comparison key: accents and punctuation ignored.
  FUNCTION match_key(p_text VARCHAR2) RETURN VARCHAR2 DETERMINISTIC;
  -- Why a cleaned name is unusable, or NULL when it is fine.
  FUNCTION name_problem(p_level VARCHAR2, p_name VARCHAR2) RETURN VARCHAR2;
  -- The dataset writes "East"; the official name is "Eastern Province".
  FUNCTION province_name(p_text VARCHAR2) RETURN VARCHAR2 DETERMINISTIC;

  PROCEDURE load_villages;
  PROCEDURE load_places;
  -- Both, in order. Safe to rerun: staging and divisions are rebuilt.
  PROCEDURE load_all;

  -- What was read, loaded and rejected, with the reasons (DBMS_OUTPUT).
  PROCEDURE print_load_report;
END geo_pkg;
/

CREATE OR REPLACE PACKAGE BODY geo_pkg AS
  FUNCTION clean_name(p_text VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN REGEXP_REPLACE(
             TRIM(REGEXP_REPLACE(REGEXP_REPLACE(p_text, '[[:cntrl:]]', ' '), '[[:space:]]+', ' ')),
             ' ?- ?', '-');
  END;

  FUNCTION match_key(p_text VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN REGEXP_REPLACE(
             UPPER(TRANSLATE(clean_name(p_text), 'éèêëÉÈàâáíîïóôúûüçÇ', 'eeeeEEaaaiiioouuucC')),
             '[^A-Z0-9]', '');
  END;

  FUNCTION name_problem(p_level VARCHAR2, p_name VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    IF p_name IS NULL THEN
      RETURN 'missing ' || p_level || ' name';
    ELSIF LENGTH(p_name) > 80 THEN
      RETURN p_level || ' name longer than 80 characters';
    ELSIF NOT REGEXP_LIKE(p_name, '^[[:alpha:]0-9][[:alpha:]0-9 .''’-]*$') THEN
      RETURN p_level || ' name "' || p_name || '" has characters a place name cannot have';
    END IF;
    RETURN NULL;
  END;

  FUNCTION province_name(p_text VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN CASE UPPER(clean_name(p_text))
             WHEN 'EAST'   THEN 'Eastern Province'
             WHEN 'WEST'   THEN 'Western Province'
             WHEN 'NORTH'  THEN 'Northern Province'
             WHEN 'SOUTH'  THEN 'Southern Province'
             WHEN 'KIGALI' THEN 'Kigali City'
             WHEN 'EASTERN PROVINCE'  THEN 'Eastern Province'
             WHEN 'WESTERN PROVINCE'  THEN 'Western Province'
             WHEN 'NORTHERN PROVINCE' THEN 'Northern Province'
             WHEN 'SOUTHERN PROVINCE' THEN 'Southern Province'
             WHEN 'KIGALI CITY'       THEN 'Kigali City'
           END;
  END;

  PROCEDURE reject(p_source VARCHAR2, p_line NUMBER, p_raw VARCHAR2, p_reason VARCHAR2) IS
  BEGIN
    INSERT INTO stg_reject (source, line_no, raw_text, reason)
    VALUES (p_source, p_line, p_raw, SUBSTR(p_reason, 1, 300));
  END;

  PROCEDURE correct(p_source VARCHAR2, p_line NUMBER, p_field VARCHAR2, p_old VARCHAR2,
                    p_new VARCHAR2, p_reason VARCHAR2) IS
  BEGIN
    INSERT INTO stg_correction (source, line_no, field, old_value, new_value, reason)
    VALUES (p_source, p_line, p_field, p_old, p_new, p_reason);
  END;

  PROCEDURE load_villages IS
    -- Raw rows are read from the external table in batches (BULK COLLECT)
    -- and written to staging in one round trip per batch (FORALL).
    CURSOR c_raw IS
      SELECT line_no,
             SUBSTR(province || ',' || district || ',' || sector || ',' || cell || ',' || village, 1, 1000) raw_text,
             province_name(province) province, clean_name(district) district, clean_name(sector) sector,
             clean_name(cell) cell, clean_name(village) village,
             province raw_province, district raw_district, sector raw_sector, cell raw_cell, village raw_village
        FROM ext_village;
    TYPE t_rows IS TABLE OF c_raw%ROWTYPE;
    TYPE t_lines IS TABLE OF NUMBER;
    TYPE t_texts IS TABLE OF VARCHAR2(1000);
    v_rows     t_rows;
    v_ok       t_lines := t_lines();
    v_bad      t_lines := t_lines();
    v_bad_raw  t_texts := t_texts();
    v_bad_why  t_texts := t_texts();
    v_problem  VARCHAR2(300);
  BEGIN
    DELETE FROM stg_reject WHERE source = 'VILLAGES';
    DELETE FROM stg_correction WHERE source = 'VILLAGES';
    DELETE FROM stg_village;

    OPEN c_raw;
    LOOP
      FETCH c_raw BULK COLLECT INTO v_rows LIMIT 2000;
      EXIT WHEN v_rows.COUNT = 0;
      FORALL i IN 1 .. v_rows.COUNT
        INSERT INTO stg_village (line_no, raw_text, province, district, sector, cell, village)
        VALUES (v_rows(i).line_no, v_rows(i).raw_text, v_rows(i).province, v_rows(i).district,
                v_rows(i).sector, v_rows(i).cell, v_rows(i).village);
      -- Log every value that cleaning changed.
      FOR i IN 1 .. v_rows.COUNT LOOP
        IF v_rows(i).province IS NOT NULL AND v_rows(i).province <> v_rows(i).raw_province THEN
          correct('VILLAGES', v_rows(i).line_no, 'province', v_rows(i).raw_province, v_rows(i).province,
                  'short province name replaced by the official one');
        END IF;
        IF v_rows(i).district <> v_rows(i).raw_district THEN
          correct('VILLAGES', v_rows(i).line_no, 'district', v_rows(i).raw_district, v_rows(i).district, 'spacing fixed');
        END IF;
        IF v_rows(i).sector <> v_rows(i).raw_sector THEN
          correct('VILLAGES', v_rows(i).line_no, 'sector', v_rows(i).raw_sector, v_rows(i).sector, 'spacing fixed');
        END IF;
        IF v_rows(i).cell <> v_rows(i).raw_cell THEN
          correct('VILLAGES', v_rows(i).line_no, 'cell', v_rows(i).raw_cell, v_rows(i).cell, 'spacing fixed');
        END IF;
        IF v_rows(i).village <> v_rows(i).raw_village THEN
          correct('VILLAGES', v_rows(i).line_no, 'village', v_rows(i).raw_village, v_rows(i).village, 'spacing fixed');
        END IF;
      END LOOP;
      -- Per-row checks, collected so the verdicts are also written in bulk.
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_problem := CASE WHEN v_rows(i).province IS NULL
                          THEN 'unknown province in "' || v_rows(i).raw_text || '"' END;
        v_problem := COALESCE(v_problem,
                              name_problem('district', v_rows(i).district),
                              name_problem('sector', v_rows(i).sector),
                              name_problem('cell', v_rows(i).cell),
                              name_problem('village', v_rows(i).village));
        IF v_problem IS NULL THEN
          v_ok.EXTEND; v_ok(v_ok.COUNT) := v_rows(i).line_no;
        ELSE
          v_bad.EXTEND; v_bad(v_bad.COUNT) := v_rows(i).line_no;
          v_bad_raw.EXTEND; v_bad_raw(v_bad_raw.COUNT) := v_rows(i).raw_text;
          v_bad_why.EXTEND; v_bad_why(v_bad_why.COUNT) := v_problem;
        END IF;
      END LOOP;
    END LOOP;
    CLOSE c_raw;

    FORALL i IN 1 .. v_ok.COUNT
      UPDATE stg_village SET verdict = 'ACCEPTED' WHERE line_no = v_ok(i);
    FORALL i IN 1 .. v_bad.COUNT
      UPDATE stg_village SET verdict = 'REJECTED' WHERE line_no = v_bad(i);
    FORALL i IN 1 .. v_bad.COUNT
      INSERT INTO stg_reject (source, line_no, raw_text, reason)
      VALUES ('VILLAGES', v_bad(i), v_bad_raw(i), v_bad_why(i));

    -- The same cell spelled twice in one sector, once with a Kinyarwanda
    -- noun-class prefix (Munini / Umunini). The variant with fewer villages is
    -- folded into the other; each moved line is logged as a correction.
    FOR x IN (
      SELECT a.district, a.sector, a.cell AS variant, b.cell AS canonical
        FROM (SELECT district, sector, cell, COUNT(*) n FROM stg_village WHERE verdict = 'ACCEPTED'
               GROUP BY district, sector, cell) a
        JOIN (SELECT district, sector, cell, COUNT(*) n FROM stg_village WHERE verdict = 'ACCEPTED'
               GROUP BY district, sector, cell) b
          ON b.district = a.district AND b.sector = a.sector AND b.cell <> a.cell
       WHERE UPPER(a.cell) IN ('U' || UPPER(b.cell), 'UMU' || UPPER(b.cell), 'I' || UPPER(b.cell),
                               'A' || UPPER(b.cell), 'KU' || UPPER(b.cell))
         AND a.n < b.n) LOOP
      FOR l IN (SELECT line_no FROM stg_village
                 WHERE verdict = 'ACCEPTED' AND district = x.district AND sector = x.sector AND cell = x.variant) LOOP
        correct('VILLAGES', l.line_no, 'cell', x.variant, x.canonical,
                'cell "' || x.variant || '" is a prefixed spelling of cell "' || x.canonical || '" in '
                || x.sector || ', ' || x.district);
      END LOOP;
      UPDATE stg_village SET cell = x.canonical
       WHERE verdict = 'ACCEPTED' AND district = x.district AND sector = x.sector AND cell = x.variant;
    END LOOP;

    -- Same village twice in the same cell (case, accents and punctuation ignored):
    -- the first line wins, later ones are rejected and point back to it.
    FOR d IN (SELECT line_no, raw_text, first_line
                FROM (SELECT line_no, raw_text,
                             MIN(line_no) OVER (PARTITION BY match_key(district), match_key(sector),
                                                             match_key(cell), match_key(village)) first_line
                        FROM stg_village WHERE verdict = 'ACCEPTED')
               WHERE line_no <> first_line) LOOP
      UPDATE stg_village SET verdict = 'REJECTED' WHERE line_no = d.line_no;
      reject('VILLAGES', d.line_no, d.raw_text, 'duplicate of line ' || d.first_line);
    END LOOP;

    -- A district may sit in only one province, a sector in one district, ...
    FOR r IN (SELECT district, COUNT(DISTINCT province) n FROM stg_village
               WHERE verdict = 'ACCEPTED' GROUP BY district HAVING COUNT(DISTINCT province) > 1) LOOP
      err_pkg.raise_error(err_pkg.c_bad_input,
        'District ' || r.district || ' appears under ' || r.n || ' provinces; fix the source file.');
    END LOOP;

    MERGE INTO province t
    -- Sorted, so every fresh load gives each area the same id.
    USING (SELECT DISTINCT province FROM stg_village WHERE verdict = 'ACCEPTED' ORDER BY province) s
       ON (t.name = s.province)
     WHEN NOT MATCHED THEN INSERT (name) VALUES (s.province);

    MERGE INTO district t
    USING (SELECT DISTINCT p.province_id, s.district
             FROM stg_village s JOIN province p ON p.name = s.province
            WHERE s.verdict = 'ACCEPTED' ORDER BY s.district) s
       ON (t.name = s.district)
     WHEN NOT MATCHED THEN INSERT (province_id, name) VALUES (s.province_id, s.district);

    MERGE INTO sector t
    USING (SELECT DISTINCT d.district_id, s.sector
             FROM stg_village s JOIN district d ON d.name = s.district
            WHERE s.verdict = 'ACCEPTED' ORDER BY d.district_id, s.sector) s
       ON (t.district_id = s.district_id AND t.name = s.sector)
     WHEN NOT MATCHED THEN INSERT (district_id, name) VALUES (s.district_id, s.sector);

    MERGE INTO cell t
    USING (SELECT DISTINCT se.sector_id, s.cell
             FROM stg_village s
             JOIN district d ON d.name = s.district
             JOIN sector se ON se.district_id = d.district_id AND se.name = s.sector
            WHERE s.verdict = 'ACCEPTED' ORDER BY se.sector_id, s.cell) s
       ON (t.sector_id = s.sector_id AND t.name = s.cell)
     WHEN NOT MATCHED THEN INSERT (sector_id, name) VALUES (s.sector_id, s.cell);

    MERGE INTO village t
    USING (SELECT c.cell_id, s.village
             FROM stg_village s
             JOIN district d ON d.name = s.district
             JOIN sector se ON se.district_id = d.district_id AND se.name = s.sector
             JOIN cell c ON c.sector_id = se.sector_id AND c.name = s.cell
            WHERE s.verdict = 'ACCEPTED' ORDER BY c.cell_id, s.village) s
       ON (t.cell_id = s.cell_id AND t.name = s.village)
     WHEN NOT MATCHED THEN INSERT (cell_id, name) VALUES (s.cell_id, s.village);
  END load_villages;

  PROCEDURE load_places IS
    v_problem VARCHAR2(300);
    v_matches PLS_INTEGER;
    v_village NUMBER;
  BEGIN
    DELETE FROM stg_reject WHERE source = 'PLACES';
    DELETE FROM stg_place;
    UPDATE village SET latitude = NULL, longitude = NULL, location_source = NULL
     WHERE location_source LIKE 'OSM %';
    DELETE FROM stg_village_key;
    INSERT INTO stg_village_key
    SELECT v.village_id, match_key(d.name), match_key(s.name), match_key(v.name)
      FROM village v
      JOIN cell c ON c.cell_id = v.cell_id
      JOIN sector s ON s.sector_id = c.sector_id
      JOIN district d ON d.district_id = s.district_id;

    INSERT INTO stg_place (line_no, raw_text, osm_id, name, place, district, sector, lon, lat)
    SELECT line_no,
           SUBSTR(osm_id || ',' || name || ',' || place || ',' || district || ',' || sector
                  || ',' || lon || ',' || lat, 1, 1000),
           clean_name(osm_id), clean_name(COALESCE(name, name_rw)), LOWER(clean_name(place)),
           clean_name(district), clean_name(sector),
           TO_NUMBER(lon DEFAULT NULL ON CONVERSION ERROR),
           TO_NUMBER(lat DEFAULT NULL ON CONVERSION ERROR)
      FROM ext_place;

    FOR r IN (SELECT * FROM stg_place ORDER BY line_no) LOOP
      v_problem := NULL;
      v_village := NULL;
      IF r.name IS NULL THEN
        v_problem := 'place has no name';
      ELSIF r.place IS NULL OR r.place NOT IN ('village', 'hamlet', 'isolated_dwelling', 'suburb', 'neighbourhood') THEN
        v_problem := 'place type "' || NVL(r.place, '(none)') || '" is not a village-level place';
      ELSIF r.lat IS NULL OR r.lon IS NULL
         OR r.lat NOT BETWEEN -2.9 AND -1.0 OR r.lon NOT BETWEEN 28.8 AND 31.0 THEN
        v_problem := 'coordinates missing or outside Rwanda';
      ELSIF r.district IS NULL OR r.sector IS NULL THEN
        v_problem := 'no district or sector given';
      ELSE
        SELECT COUNT(*), MIN(k.village_id) INTO v_matches, v_village
          FROM stg_village_key k
         WHERE k.district_key = match_key(r.district)
           AND k.sector_key   = match_key(r.sector)
           AND k.village_key  = match_key(r.name);
        IF v_matches = 0 THEN
          v_problem := 'no village named "' || r.name || '" in ' || r.sector || ', ' || r.district;
        ELSIF v_matches > 1 THEN
          v_problem := v_matches || ' villages named "' || r.name || '" in ' || r.sector
                       || '; cannot tell which one';
          v_village := NULL;
        ELSE
          SELECT MIN(line_no) INTO v_matches FROM stg_place
           WHERE village_id = v_village AND verdict = 'ACCEPTED';
          IF v_matches IS NOT NULL THEN
            v_problem := 'village already located by line ' || v_matches;
            v_village := NULL;
          END IF;
        END IF;
      END IF;

      IF v_problem IS NULL THEN
        UPDATE stg_place SET verdict = 'ACCEPTED', village_id = v_village WHERE line_no = r.line_no;
        UPDATE village SET latitude = ROUND(r.lat, 6), longitude = ROUND(r.lon, 6),
                           location_source = 'OSM ' || r.osm_id
         WHERE village_id = v_village;
      ELSE
        UPDATE stg_place SET verdict = 'REJECTED' WHERE line_no = r.line_no;
        reject('PLACES', r.line_no, r.raw_text, v_problem);
      END IF;
    END LOOP;
  END load_places;

  PROCEDURE load_all IS
  BEGIN
    load_villages;
    load_places;
    COMMIT;
  END;

  PROCEDURE print_load_report IS
    PROCEDURE line(p_label VARCHAR2, p_value VARCHAR2) IS
    BEGIN
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(p_label, 46, '.') || ' ' || LPAD(p_value, 12));
    END;
    FUNCTION n(p_sql VARCHAR2) RETURN VARCHAR2 IS
      v NUMBER;
    BEGIN
      EXECUTE IMMEDIATE p_sql INTO v;
      RETURN TO_CHAR(v, 'FM999G999');
    END;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('LOAD REPORT');
    DBMS_OUTPUT.PUT_LINE('Administrative divisions (knowbee/rwanda, villages.csv)');
    line('raw lines read', n('SELECT COUNT(*) FROM stg_village'));
    line('accepted', n('SELECT COUNT(*) FROM stg_village WHERE verdict = ''ACCEPTED'''));
    line('rejected', n('SELECT COUNT(*) FROM stg_village WHERE verdict = ''REJECTED'''));
    line('provinces / districts', n('SELECT COUNT(*) FROM province') || ' / ' || n('SELECT COUNT(*) FROM district'));
    line('sectors / cells', n('SELECT COUNT(*) FROM sector') || ' / ' || n('SELECT COUNT(*) FROM cell'));
    line('villages', n('SELECT COUNT(*) FROM village'));
    line('values corrected and kept', n('SELECT COUNT(*) FROM stg_correction WHERE source = ''VILLAGES'''));
    FOR r IN (SELECT reason, COUNT(*) c FROM stg_correction WHERE source = 'VILLAGES' GROUP BY reason ORDER BY c DESC) LOOP
      DBMS_OUTPUT.PUT_LINE('    corrected ' || LPAD(r.c, 6) || '  ' || r.reason);
    END LOOP;
    FOR r IN (SELECT REGEXP_REPLACE(reason, '(line|"[^"]*") [0-9]*.*$', '\1 ...') reason, COUNT(*) c
                FROM stg_reject WHERE source = 'VILLAGES' GROUP BY REGEXP_REPLACE(reason, '(line|"[^"]*") [0-9]*.*$', '\1 ...')
               ORDER BY c DESC) LOOP
      line('  rejected: ' || SUBSTR(r.reason, 1, 40), r.c);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Populated places (HOTOSM / OpenStreetMap, places.csv)');
    line('raw lines read', n('SELECT COUNT(*) FROM stg_place'));
    line('accepted (village located)', n('SELECT COUNT(*) FROM stg_place WHERE verdict = ''ACCEPTED'''));
    line('rejected', n('SELECT COUNT(*) FROM stg_place WHERE verdict = ''REJECTED'''));
    FOR r IN (SELECT CASE WHEN reason LIKE 'no village named%' THEN 'name not found in that sector'
                          WHEN reason LIKE 'place type%' THEN 'not a village-level place'
                          WHEN reason LIKE '%villages named%' THEN 'ambiguous: several villages match'
                          WHEN reason LIKE 'village already located%' THEN 'village already located by another point'
                          ELSE reason END reason, COUNT(*) c
                FROM stg_reject WHERE source = 'PLACES'
               GROUP BY CASE WHEN reason LIKE 'no village named%' THEN 'name not found in that sector'
                             WHEN reason LIKE 'place type%' THEN 'not a village-level place'
                             WHEN reason LIKE '%villages named%' THEN 'ambiguous: several villages match'
                             WHEN reason LIKE 'village already located%' THEN 'village already located by another point'
                             ELSE reason END
               ORDER BY c DESC) LOOP
      line('  rejected: ' || SUBSTR(r.reason, 1, 40), r.c);
    END LOOP;
    line('villages with coordinates', n('SELECT COUNT(*) FROM village WHERE latitude IS NOT NULL'));
  END;
END geo_pkg;
/
