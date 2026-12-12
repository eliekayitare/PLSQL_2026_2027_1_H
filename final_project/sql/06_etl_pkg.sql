CREATE OR REPLACE PACKAGE cyber_etl_pkg AUTHID DEFINER AS
  PROCEDURE load_external(p_source_file VARCHAR2, p_batch_id OUT NUMBER);
  PROCEDURE promote_batch(p_batch_id NUMBER);
END cyber_etl_pkg;
/

CREATE OR REPLACE PACKAGE BODY cyber_etl_pkg AS
  TYPE t_ext_rec IS RECORD (
    event_datetime VARCHAR2(4000), host_name VARCHAR2(4000), source_ip_numeric VARCHAR2(4000),
    protocol_code VARCHAR2(4000), event_type VARCHAR2(4000), source_port VARCHAR2(4000),
    destination_port VARCHAR2(4000), source_ip_text VARCHAR2(4000), country_code VARCHAR2(4000),
    country_name VARCHAR2(4000), locale_name VARCHAR2(4000), locale_abbr VARCHAR2(4000),
    postal_code VARCHAR2(4000), latitude_text VARCHAR2(4000), longitude_text VARCHAR2(4000),
    trailing_field VARCHAR2(4000)
  );
  TYPE t_ext_tab IS TABLE OF t_ext_rec;
  TYPE t_stage_rec IS RECORD (
    stg_row_id NUMBER, raw_datetime VARCHAR2(100), raw_host VARCHAR2(200), raw_src VARCHAR2(100),
    raw_proto VARCHAR2(80), raw_type VARCHAR2(100), raw_spt VARCHAR2(100), raw_dpt VARCHAR2(100),
    raw_srcstr VARCHAR2(100), raw_cc VARCHAR2(40), raw_country VARCHAR2(200), raw_locale VARCHAR2(200),
    raw_localeabbr VARCHAR2(80), raw_postalcode VARCHAR2(80), raw_latitude VARCHAR2(80),
    raw_longitude VARCHAR2(80), raw_trailing VARCHAR2(100), raw_record CLOB
  );
  TYPE t_stage_tab IS TABLE OF t_stage_rec;
  TYPE t_num_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  TYPE t_ts_tab IS TABLE OF TIMESTAMP INDEX BY PLS_INTEGER;
  TYPE t_text_tab IS TABLE OF VARCHAR2(4000) INDEX BY PLS_INTEGER;
  TYPE t_id_cache IS TABLE OF NUMBER INDEX BY VARCHAR2(4000);
  TYPE t_seen_cache IS TABLE OF CHAR(1) INDEX BY VARCHAR2(64);

  e_bulk_errors EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bulk_errors,-24381);

  FUNCTION parse_time(p_value VARCHAR2) RETURN TIMESTAMP IS
    l_value VARCHAR2(100) := TRIM(p_value);
  BEGIN
    IF l_value IS NULL THEN RAISE_APPLICATION_ERROR(-20081,'Event date/time is blank.'); END IF;
    BEGIN RETURN TO_TIMESTAMP(l_value,'MM/DD/RR HH24:MI'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN RETURN TO_TIMESTAMP(l_value,'MM/DD/YYYY HH24:MI'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN RETURN TO_TIMESTAMP(l_value,'YYYY-MM-DD HH24:MI:SS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN RETURN TO_TIMESTAMP(l_value,'YYYY-MM-DD HH24:MI'); EXCEPTION WHEN OTHERS THEN NULL; END;
    RAISE_APPLICATION_ERROR(-20082,'Unrecognized event date/time format: '||SUBSTR(l_value,1,80));
  END;

  FUNCTION parse_integer(p_value VARCHAR2, p_label VARCHAR2, p_min NUMBER, p_max NUMBER) RETURN NUMBER IS
    l_value VARCHAR2(100) := TRIM(p_value);
    l_number NUMBER;
  BEGIN
    IF l_value IS NULL THEN RETURN NULL; END IF;
    IF NOT REGEXP_LIKE(l_value,'^[0-9]+$') THEN
      RAISE_APPLICATION_ERROR(-20083,p_label||' must contain only digits.');
    END IF;
    l_number := TO_NUMBER(l_value,'99999999999999999990','NLS_NUMERIC_CHARACTERS=''.,''');
    IF l_number<p_min OR l_number>p_max THEN
      RAISE_APPLICATION_ERROR(-20084,p_label||' must be between '||p_min||' and '||p_max||'.');
    END IF;
    RETURN l_number;
  END;

  FUNCTION parse_decimal(p_value VARCHAR2) RETURN NUMBER IS
    l_value VARCHAR2(100) := TRIM(p_value);
  BEGIN
    IF l_value IS NULL OR NOT REGEXP_LIKE(l_value,'^-?([0-9]+(\.[0-9]*)?|\.[0-9]+)$') THEN RETURN NULL; END IF;
    RETURN TO_NUMBER(l_value,'99999999999999999990D999999','NLS_NUMERIC_CHARACTERS=''.,''');
  EXCEPTION WHEN OTHERS THEN RETURN NULL;
  END;

  FUNCTION valid_ipv4(p_value VARCHAR2) RETURN BOOLEAN IS
    l_octet NUMBER;
  BEGIN
    IF p_value IS NULL OR NOT REGEXP_LIKE(p_value,
      '^[0-9]{1,3}(\.[0-9]{1,3}){3}$') THEN RETURN FALSE; END IF;
    FOR i IN 1..4 LOOP
      l_octet := TO_NUMBER(REGEXP_SUBSTR(p_value,'[^.]+',1,i));
      IF l_octet>255 THEN RETURN FALSE; END IF;
    END LOOP;
    RETURN TRUE;
  END;

  FUNCTION number_to_ipv4(p_value NUMBER) RETURN VARCHAR2 IS
    l_value NUMBER := TRUNC(p_value);
  BEGIN
    IF l_value<0 OR l_value>4294967295 THEN RETURN NULL; END IF;
    RETURN TO_CHAR(TRUNC(l_value/16777216))||'.'||
           TO_CHAR(TRUNC(MOD(l_value,16777216)/65536))||'.'||
           TO_CHAR(TRUNC(MOD(l_value,65536)/256))||'.'||TO_CHAR(MOD(l_value,256));
  END;

  FUNCTION get_dimension_id(p_table VARCHAR2, p_key_column VARCHAR2,
                            p_value VARCHAR2, p_id_column VARCHAR2) RETURN NUMBER IS
    l_sql VARCHAR2(1000);
    l_id NUMBER;
  BEGIN
    l_sql := 'select '||p_id_column||' from '||p_table||' where '||p_key_column||'=:v';
    EXECUTE IMMEDIATE l_sql INTO l_id USING p_value;
    RETURN l_id;
  END;

  PROCEDURE reject_row(p_batch_id NUMBER, p_stg_row_id NUMBER,
                       p_code VARCHAR2, p_reason VARCHAR2) IS
  BEGIN
    INSERT INTO rejected_attack_rows(batch_id,stg_row_id,rejecting_user_id,reject_code,reject_reason,raw_record)
    SELECT p_batch_id,stg_row_id,cyber_security_pkg.current_user_id,
           SUBSTR(p_code,1,40),SUBSTR(p_reason,1,1000),raw_record
      FROM stg_attack_raw WHERE stg_row_id=p_stg_row_id;
    UPDATE stg_attack_raw SET load_status='REJECTED',reject_reason=SUBSTR(p_reason,1,1000)
     WHERE stg_row_id=p_stg_row_id;
  END;

  PROCEDURE load_external(p_source_file VARCHAR2, p_batch_id OUT NUMBER) IS
    l_err VARCHAR2(1000);
    l_cursor SYS_REFCURSOR;
    l_rows t_ext_tab;
    l_batch NUMBER;
    l_raw_count NUMBER := 0;
    l_staging_done BOOLEAN := FALSE;
    l_sql VARCHAR2(2000) := 'SELECT event_datetime,host_name,source_ip_numeric,protocol_code,event_type,'||
      'source_port,destination_port,source_ip_text,country_code,country_name,locale_name,locale_abbr,'||
      'postal_code,latitude_text,longitude_text,trailing_field FROM ext_aws_honeypot';
  BEGIN
    cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER');
    IF UPPER(TRIM(p_source_file))<>'AWS_HONEYPOT_MARX-GEO.CSV' THEN
      RAISE_APPLICATION_ERROR(-20094,'The external table is configured for AWS_Honeypot_marx-geo.csv. Place that exact filename in DATA_DIR.');
    END IF;
    INSERT INTO import_batches(source_name,source_file,external_badfile,imported_by,batch_status,notes)
    VALUES ('Kaggle AWS Honeypot Attack Data',p_source_file,'aws_honeypot.bad',
            cyber_security_pkg.current_user_id,'STARTED',
            'Raw CSV rows are staged before validation. Exact repeated fingerprints are retained and flagged.')
    RETURNING batch_id INTO l_batch;
    p_batch_id := l_batch;
    INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
    VALUES (cyber_security_pkg.current_user_id,'START_IMPORT','IMPORT_BATCH',TO_CHAR(l_batch),p_source_file);
    OPEN l_cursor FOR l_sql;
    LOOP
      FETCH l_cursor BULK COLLECT INTO l_rows LIMIT 2000;
      EXIT WHEN l_rows.COUNT=0;
      FOR i IN 1..l_rows.COUNT LOOP
        INSERT INTO stg_attack_raw(batch_id,raw_datetime,raw_host,raw_src,raw_proto,raw_type,
          raw_spt,raw_dpt,raw_srcstr,raw_cc,raw_country,raw_locale,raw_localeabbr,raw_postalcode,
          raw_latitude,raw_longitude,raw_trailing,raw_record)
        VALUES (l_batch,l_rows(i).event_datetime,l_rows(i).host_name,l_rows(i).source_ip_numeric,
          l_rows(i).protocol_code,l_rows(i).event_type,l_rows(i).source_port,l_rows(i).destination_port,
          l_rows(i).source_ip_text,l_rows(i).country_code,l_rows(i).country_name,l_rows(i).locale_name,
          l_rows(i).locale_abbr,l_rows(i).postal_code,l_rows(i).latitude_text,l_rows(i).longitude_text,
          l_rows(i).trailing_field,
          TO_CLOB(l_rows(i).event_datetime||'|'||l_rows(i).host_name||'|'||l_rows(i).source_ip_numeric||'|'||
            l_rows(i).protocol_code||'|'||l_rows(i).event_type||'|'||l_rows(i).source_port||'|'||
            l_rows(i).destination_port||'|'||l_rows(i).source_ip_text||'|'||l_rows(i).country_code||'|'||
            l_rows(i).country_name||'|'||l_rows(i).locale_name||'|'||l_rows(i).locale_abbr||'|'||
            l_rows(i).postal_code||'|'||l_rows(i).latitude_text||'|'||l_rows(i).longitude_text||'|'||
            l_rows(i).trailing_field));
      END LOOP;
      l_raw_count := l_raw_count+l_rows.COUNT;
    END LOOP;
    CLOSE l_cursor;
    UPDATE import_batches SET raw_row_count=l_raw_count,batch_status='STAGED',
           notes='External table read complete; staged rows are now eligible for PL/SQL validation.'
     WHERE batch_id=l_batch;
    COMMIT;
    l_staging_done := TRUE;
    promote_batch(l_batch);
  EXCEPTION WHEN OTHERS THEN
    IF l_cursor%ISOPEN THEN CLOSE l_cursor; END IF;
    IF l_batch IS NOT NULL AND NOT l_staging_done THEN
      l_err := SQLERRM;
      UPDATE import_batches SET batch_status='FAILED',completed_at=SYSTIMESTAMP,
        notes=SUBSTR('External staging failed: '||l_err,1,1000) WHERE batch_id=l_batch;
      COMMIT;
    ELSIF l_staging_done THEN
      ROLLBACK;
    END IF;
    IF SQLCODE=-942 THEN
      RAISE_APPLICATION_ERROR(-20085,'External table EXT_AWS_HONEYPOT is missing. Create it with sql/07_external_table.sql first.');
    ELSE
      RAISE;
    END IF;
  END;

  PROCEDURE promote_batch(p_batch_id NUMBER) IS
    CURSOR c_stage IS
      SELECT stg_row_id,raw_datetime,raw_host,raw_src,raw_proto,raw_type,raw_spt,raw_dpt,
             raw_srcstr,raw_cc,raw_country,raw_locale,raw_localeabbr,raw_postalcode,
             raw_latitude,raw_longitude,raw_trailing,raw_record
        FROM stg_attack_raw WHERE batch_id=p_batch_id AND load_status='STAGED'
       ORDER BY stg_row_id;
    l_rows t_stage_tab;
    l_status import_batches.batch_status%TYPE;
    l_host_cache t_id_cache;
    l_country_cache t_id_cache;
    l_protocol_cache t_id_cache;
    l_type_cache t_id_cache;
    l_ip_cache t_id_cache;
    l_seen t_seen_cache;
    l_host VARCHAR2(200);
    l_cc VARCHAR2(40);
    l_proto VARCHAR2(80);
    l_type_code VARCHAR2(30);
    l_type_number NUMBER;
    l_ip VARCHAR2(100);
    l_src_num NUMBER;
    l_time TIMESTAMP;
    l_spt NUMBER;
    l_dpt NUMBER;
    l_lat NUMBER;
    l_lon NUMBER;
    l_locale VARCHAR2(200);
    l_localeabbr VARCHAR2(80);
    l_postalcode VARCHAR2(80);
    l_latitude_text VARCHAR2(80);
    l_longitude_text VARCHAR2(80);
    l_host_id NUMBER;
    l_country_id NUMBER;
    l_protocol_id NUMBER;
    l_type_id NUMBER;
    l_ip_id NUMBER;
    l_fingerprint VARCHAR2(64);
    l_duplicate CHAR(1);
    l_note VARCHAR2(500);
    l_bad_code VARCHAR2(40);
    l_bad_reason VARCHAR2(1000);
    l_concat VARCHAR2(2000);
    l_n PLS_INTEGER;
    l_loaded NUMBER;
    l_rejected NUMBER;
    l_duplicates NUMBER;
    l_bulk_index PLS_INTEGER;
    l_bulk_code NUMBER;

    c_batch t_num_tab; c_stg t_num_tab; c_time t_ts_tab; c_host t_num_tab;
    c_ip t_num_tab; c_ipnum t_num_tab; c_proto t_num_tab; c_type t_num_tab;
    c_spt t_num_tab; c_dpt t_num_tab; c_country t_num_tab; c_locale t_text_tab;
    c_locale_code t_text_tab; c_postal t_text_tab; c_lat t_num_tab; c_lon t_num_tab;
    c_fingerprint t_text_tab; c_duplicate t_text_tab; c_note t_text_tab;
  BEGIN
    cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER');
    SELECT batch_status INTO l_status FROM import_batches WHERE batch_id=p_batch_id FOR UPDATE;
    IF l_status<>'STAGED' THEN
      RAISE_APPLICATION_ERROR(-20086,'Only a STAGED import batch can be promoted. Current status: '||l_status||'.');
    END IF;

    -- Populate dimensions once from the staged values before row-level cleaning.
    MERGE INTO monitored_hosts h
    USING (SELECT LOWER(TRIM(raw_host)) host_code FROM stg_attack_raw
            WHERE batch_id=p_batch_id AND TRIM(raw_host) IS NOT NULL AND LENGTH(TRIM(raw_host))<=80
            GROUP BY LOWER(TRIM(raw_host))) s
       ON (LOWER(h.host_code)=s.host_code)
    WHEN NOT MATCHED THEN INSERT (host_code,display_name) VALUES (s.host_code,INITCAP(REPLACE(s.host_code,'-',' ')));

    MERGE INTO countries c
    USING (SELECT SUBSTR(UPPER(TRIM(raw_cc)),1,8) country_code, MAX(TRIM(raw_country)) country_name
             FROM stg_attack_raw WHERE batch_id=p_batch_id AND TRIM(raw_cc) IS NOT NULL
            GROUP BY SUBSTR(UPPER(TRIM(raw_cc)),1,8)) s
       ON (c.country_code=s.country_code)
    WHEN MATCHED THEN UPDATE SET c.country_name=COALESCE(s.country_name,c.country_name)
    WHEN NOT MATCHED THEN INSERT (country_code,country_name)
         VALUES (s.country_code,COALESCE(s.country_name,s.country_code));

    MERGE INTO attack_types a
    USING (SELECT DISTINCT 'TYPE_'||TO_CHAR(TO_NUMBER(TRIM(raw_type))) type_code,
                  'Source event type '||TRIM(raw_type) type_label,TRIM(raw_type) source_value
             FROM stg_attack_raw WHERE batch_id=p_batch_id AND REGEXP_LIKE(TRIM(raw_type),'^[0-9]{1,2}$')) s
       ON (a.type_code=s.type_code)
    WHEN NOT MATCHED THEN INSERT (type_code,type_label,source_value)
         VALUES (s.type_code,s.type_label,s.source_value);

    OPEN c_stage;
    LOOP
      FETCH c_stage BULK COLLECT INTO l_rows LIMIT 1000;
      EXIT WHEN l_rows.COUNT=0;
      l_n := 0;
      FOR i IN 1..l_rows.COUNT LOOP
        l_bad_code := NULL; l_bad_reason := NULL; l_note := NULL;
        l_host := LOWER(TRIM(l_rows(i).raw_host));
        l_proto := UPPER(TRIM(l_rows(i).raw_proto));
        l_cc := SUBSTR(UPPER(TRIM(l_rows(i).raw_cc)),1,8);
        l_ip := TRIM(l_rows(i).raw_srcstr);
        l_locale := TRIM(l_rows(i).raw_locale);
        l_localeabbr := TRIM(l_rows(i).raw_localeabbr);
        l_postalcode := TRIM(l_rows(i).raw_postalcode);
        l_latitude_text := TRIM(l_rows(i).raw_latitude);
        l_longitude_text := TRIM(l_rows(i).raw_longitude);
        l_src_num := NULL; l_ip_id := NULL; l_country_id := NULL;
        l_spt := NULL; l_dpt := NULL; l_lat := NULL; l_lon := NULL;

        BEGIN
          l_time := parse_time(l_rows(i).raw_datetime);
          IF l_host IS NULL THEN RAISE_APPLICATION_ERROR(-20087,'Monitored host is blank.'); END IF;
          IF LENGTH(l_host)>80 THEN RAISE_APPLICATION_ERROR(-20087,'Monitored host exceeds 80 characters.'); END IF;
          IF l_proto IS NULL OR l_proto NOT IN ('TCP','UDP','ICMP') THEN
            RAISE_APPLICATION_ERROR(-20088,'Protocol must be TCP, UDP, or ICMP.');
          END IF;
          IF TRIM(l_rows(i).raw_spt) IS NOT NULL THEN l_spt := parse_integer(l_rows(i).raw_spt,'Source port',0,65535); END IF;
          IF TRIM(l_rows(i).raw_dpt) IS NOT NULL THEN l_dpt := parse_integer(l_rows(i).raw_dpt,'Destination port',0,65535); END IF;

          IF TRIM(l_rows(i).raw_src) IS NOT NULL THEN
            BEGIN l_src_num := parse_integer(l_rows(i).raw_src,'Numeric source IP',0,4294967295);
            EXCEPTION WHEN OTHERS THEN l_note := 'Numeric source IP omitted because it was not a valid unsigned IPv4 integer.'; END;
          END IF;
          IF l_ip IS NULL AND l_src_num IS NOT NULL THEN l_ip := number_to_ipv4(l_src_num); END IF;
          IF l_ip IS NOT NULL AND NOT valid_ipv4(l_ip) THEN
            RAISE_APPLICATION_ERROR(-20089,'Source IP text is not a valid IPv4 address.');
          END IF;

          IF TRIM(l_rows(i).raw_type) IS NULL THEN
            l_type_code := 'UNKNOWN';
            l_note := SUBSTR(NVL(l_note||' ','')||'Missing source event type normalized to UNKNOWN.',1,500);
          ELSE
            IF NOT REGEXP_LIKE(TRIM(l_rows(i).raw_type),'^[0-9]{1,2}$') THEN
              RAISE_APPLICATION_ERROR(-20090,'Event type must be a numeric source code or blank.');
            END IF;
            l_type_number := TO_NUMBER(TRIM(l_rows(i).raw_type));
            l_type_code := 'TYPE_'||TO_CHAR(l_type_number);
          END IF;

          IF l_ip IS NOT NULL THEN
            IF l_ip_cache.EXISTS(l_ip) THEN l_ip_id := l_ip_cache(l_ip);
            ELSE
              MERGE INTO source_ips d USING (SELECT l_ip ip_address FROM dual) s
                 ON (d.ip_address=s.ip_address)
              WHEN NOT MATCHED THEN INSERT (ip_address) VALUES (s.ip_address);
              l_ip_id := get_dimension_id('source_ips','ip_address',l_ip,'source_ip_id');
              l_ip_cache(l_ip) := l_ip_id;
            END IF;
          END IF;
          IF l_cc IS NOT NULL THEN
            IF l_country_cache.EXISTS(l_cc) THEN l_country_id := l_country_cache(l_cc);
            ELSE
              l_country_id := get_dimension_id('countries','country_code',l_cc,'country_id');
              l_country_cache(l_cc) := l_country_id;
            END IF;
          END IF;
          IF l_host_cache.EXISTS(l_host) THEN l_host_id := l_host_cache(l_host);
          ELSE
            l_host_id := get_dimension_id('monitored_hosts','host_code',l_host,'host_id');
            l_host_cache(l_host) := l_host_id;
          END IF;
          IF l_protocol_cache.EXISTS(l_proto) THEN l_protocol_id := l_protocol_cache(l_proto);
          ELSE
            l_protocol_id := get_dimension_id('network_protocols','protocol_code',l_proto,'protocol_id');
            l_protocol_cache(l_proto) := l_protocol_id;
          END IF;
          IF l_type_cache.EXISTS(l_type_code) THEN l_type_id := l_type_cache(l_type_code);
          ELSE
            l_type_id := get_dimension_id('attack_types','type_code',l_type_code,'attack_type_id');
            l_type_cache(l_type_code) := l_type_id;
          END IF;

          IF TRIM(l_rows(i).raw_trailing) IS NOT NULL THEN
            IF UPPER(NVL(l_locale,'~'))='WASHINGTON' AND UPPER(NVL(l_localeabbr,'~'))='D.C.' THEN
              l_locale := l_locale||', '||l_localeabbr;
              l_localeabbr := l_postalcode;
              l_postalcode := l_latitude_text;
              l_latitude_text := l_longitude_text;
              l_longitude_text := TRIM(l_rows(i).raw_trailing);
              l_note := SUBSTR(NVL(l_note||' ','')||
                'Repaired the known unquoted Washington, D.C. comma shift; the original 16 fields remain in staging.',1,500);
            ELSE
              RAISE_APPLICATION_ERROR(-20091,'Unexpected nonblank trailing field; source column alignment is unknown.');
            END IF;
          END IF;

          l_lat := parse_decimal(l_latitude_text);
          l_lon := parse_decimal(l_longitude_text);
          IF l_lat IS NOT NULL AND (l_lat < -90 OR l_lat > 90) THEN
            l_lat := NULL; l_note := SUBSTR(NVL(l_note||' ','')||'Out-of-range latitude set to NULL.',1,500);
          END IF;
          IF l_lon IS NOT NULL AND (l_lon < -180 OR l_lon > 180) THEN
            l_lon := NULL; l_note := SUBSTR(NVL(l_note||' ','')||'Out-of-range longitude set to NULL.',1,500);
          END IF;
          IF (l_latitude_text IS NOT NULL AND l_lat IS NULL) OR
             (l_longitude_text IS NOT NULL AND l_lon IS NULL) THEN
            l_note := SUBSTR(NVL(l_note||' ','')||'Unparseable coordinate set to NULL.',1,500);
          END IF;

          l_concat := TO_CHAR(l_time,'YYYYMMDDHH24MI')||'|'||l_host||'|'||NVL(TO_CHAR(l_src_num),'~')||'|'||
                      NVL(l_ip,'~')||'|'||l_proto||'|'||l_type_code||'|'||NVL(TO_CHAR(l_spt),'~')||'|'||
                      NVL(TO_CHAR(l_dpt),'~')||'|'||NVL(l_cc,'~')||'|'||NVL(TRIM(l_rows(i).raw_country),'~')||'|'||
                      NVL(l_locale,'~')||'|'||NVL(l_localeabbr,'~')||'|'||NVL(l_postalcode,'~')||'|'||
                      NVL(TO_CHAR(l_lat,'TM9','NLS_NUMERIC_CHARACTERS=''.,'''),'~')||'|'||
                      NVL(TO_CHAR(l_lon,'TM9','NLS_NUMERIC_CHARACTERS=''.,'''),'~');
          SELECT LOWER(RAWTOHEX(STANDARD_HASH(l_concat,'SHA256'))) INTO l_fingerprint FROM dual;
          IF l_seen.EXISTS(l_fingerprint) THEN
            l_duplicate := 'Y';
          ELSE
            SELECT COUNT(*) INTO l_loaded FROM incidents WHERE event_fingerprint=l_fingerprint;
            l_duplicate := CASE WHEN l_loaded>0 THEN 'Y' ELSE 'N' END;
            l_seen(l_fingerprint) := 'Y';
          END IF;
          IF l_duplicate='Y' THEN
            l_note := SUBSTR(NVL(l_note||' ','')||
              'Repeated normalized row fingerprint; retained as a separate observation because minute-resolution timestamps cannot prove duplicate ingestion.',1,500);
          END IF;

          l_n := l_n+1;
          c_batch(l_n):=p_batch_id; c_stg(l_n):=l_rows(i).stg_row_id; c_time(l_n):=l_time;
          c_host(l_n):=l_host_id; c_ip(l_n):=l_ip_id; c_ipnum(l_n):=l_src_num;
          c_proto(l_n):=l_protocol_id; c_type(l_n):=l_type_id; c_spt(l_n):=l_spt; c_dpt(l_n):=l_dpt;
          c_country(l_n):=l_country_id; c_locale(l_n):=SUBSTR(l_locale,1,120);
          c_locale_code(l_n):=SUBSTR(l_localeabbr,1,30);
          c_postal(l_n):=SUBSTR(l_postalcode,1,30); c_lat(l_n):=l_lat; c_lon(l_n):=l_lon;
          c_fingerprint(l_n):=l_fingerprint; c_duplicate(l_n):=l_duplicate; c_note(l_n):=l_note;
        EXCEPTION WHEN OTHERS THEN
          l_bad_reason := SQLERRM;
          l_bad_code := CASE
            WHEN SQLCODE=-20081 OR SQLCODE=-20082 THEN 'BAD_DATETIME'
            WHEN SQLCODE=-20083 OR SQLCODE=-20084 THEN 'BAD_PORT'
            WHEN SQLCODE=-20088 THEN 'BAD_PROTOCOL'
            WHEN SQLCODE=-20089 THEN 'BAD_SOURCE_IP'
            WHEN SQLCODE=-20090 THEN 'BAD_EVENT_TYPE'
            WHEN SQLCODE=-1400 OR SQLCODE=-20087 THEN 'MISSING_REQUIRED_FIELD'
            ELSE 'ROW_VALIDATION_ERROR'
          END;
          reject_row(p_batch_id,l_rows(i).stg_row_id,l_bad_code,l_bad_reason);
        END;
      END LOOP;

      IF l_n>0 THEN
        BEGIN
          FORALL j IN 1..l_n SAVE EXCEPTIONS
            INSERT INTO incidents(batch_id,source_stg_row_id,event_time,host_id,source_ip_id,source_ip_numeric,
              protocol_id,attack_type_id,source_port,destination_port,country_id,source_locale,locale_code,
              postal_code,source_latitude,source_longitude,severity_id,status_id,event_fingerprint,
              potential_duplicate_flag,cleaning_note)
            VALUES (c_batch(j),c_stg(j),c_time(j),c_host(j),c_ip(j),c_ipnum(j),c_proto(j),c_type(j),
              c_spt(j),c_dpt(j),c_country(j),c_locale(j),c_locale_code(j),c_postal(j),c_lat(j),c_lon(j),
              NULL,NULL,c_fingerprint(j),c_duplicate(j),c_note(j));
        EXCEPTION WHEN e_bulk_errors THEN
          FOR k IN 1..SQL%BULK_EXCEPTIONS.COUNT LOOP
            l_bulk_index := SQL%BULK_EXCEPTIONS(k).ERROR_INDEX;
            l_bulk_code := SQL%BULK_EXCEPTIONS(k).ERROR_CODE;
            reject_row(p_batch_id,c_stg(l_bulk_index),'DATABASE_CONSTRAINT',
                       SUBSTR('Database rejected cleaned row: '||SQLERRM(-l_bulk_code),1,1000));
          END LOOP;
        END;
      END IF;

      UPDATE stg_attack_raw s
         SET load_status=CASE WHEN EXISTS (SELECT 1 FROM incidents i WHERE i.source_stg_row_id=s.stg_row_id
                                                     AND i.potential_duplicate_flag='Y')
                              THEN 'LOADED_DUPLICATE_RETAINED' ELSE 'LOADED' END,
             reject_reason=NULL
       WHERE s.batch_id=p_batch_id AND s.load_status='STAGED'
         AND EXISTS (SELECT 1 FROM incidents i WHERE i.source_stg_row_id=s.stg_row_id);
      COMMIT;
      c_batch.DELETE; c_stg.DELETE; c_time.DELETE; c_host.DELETE; c_ip.DELETE; c_ipnum.DELETE;
      c_proto.DELETE; c_type.DELETE; c_spt.DELETE; c_dpt.DELETE; c_country.DELETE; c_locale.DELETE;
      c_locale_code.DELETE; c_postal.DELETE; c_lat.DELETE; c_lon.DELETE; c_fingerprint.DELETE;
      c_duplicate.DELETE; c_note.DELETE;
    END LOOP;
    CLOSE c_stage;

    SELECT COUNT(*) INTO l_loaded FROM incidents WHERE batch_id=p_batch_id;
    SELECT COUNT(*) INTO l_rejected FROM rejected_attack_rows WHERE batch_id=p_batch_id;
    SELECT COUNT(*) INTO l_duplicates FROM incidents WHERE batch_id=p_batch_id AND potential_duplicate_flag='Y';
    UPDATE import_batches SET batch_status='PROMOTED',completed_at=SYSTIMESTAMP,
      loaded_row_count=l_loaded,rejected_row_count=l_rejected,retained_duplicate_count=l_duplicates
     WHERE batch_id=p_batch_id;
    INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
    VALUES (cyber_security_pkg.current_user_id,'PROMOTE_IMPORT','IMPORT_BATCH',TO_CHAR(p_batch_id),
            'loaded='||l_loaded||'; rejected='||l_rejected||'; exact repeats retained='||l_duplicates);
    COMMIT;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    IF c_stage%ISOPEN THEN CLOSE c_stage; END IF;
    RAISE_APPLICATION_ERROR(-20086,'Import batch was not found, or a staged reference value could not be resolved.');
  WHEN OTHERS THEN
    IF c_stage%ISOPEN THEN CLOSE c_stage; END IF;
    RAISE;
  END;
END cyber_etl_pkg;
/
