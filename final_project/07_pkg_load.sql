
CREATE OR REPLACE PACKAGE pkg_load AS
  PROCEDURE run_load(p_user_id IN NUMBER);
END pkg_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_load AS
  c_batch CONSTANT PLS_INTEGER := 1000;

  CURSOR c_src IS
    SELECT s.service_request_id AS src_id,
           TO_NUMBER(s.service_request_id DEFAULT NULL ON CONVERSION ERROR) AS req_id,
           ROW_NUMBER() OVER (PARTITION BY s.service_request_id ORDER BY s.objectid) AS rn,
           x.request_id AS existing_id,
           ag.agency_id, ty.service_type_id, st.status_id, ar.area_id,
           s.status AS raw_status, s.agency_responsible AS raw_agency,
           SUBSTR(s.status_notes,1,1000) AS status_notes,
           SUBSTR(s.address,1,300) AS address,
           TO_NUMBER(s.lat DEFAULT NULL ON CONVERSION ERROR) AS lat,
           TO_NUMBER(s.lon DEFAULT NULL ON CONVERSION ERROR) AS lon,
           SUBSTR(s.media_url,1,1000) AS media_url,
           s.requested_datetime AS raw_requested, s.closed_datetime AS raw_closed,
           CAST(TO_TIMESTAMP_TZ(s.requested_datetime DEFAULT NULL ON CONVERSION ERROR,
                'YYYY-MM-DD HH24:MI:SSTZH') AT TIME ZONE 'UTC' AS TIMESTAMP) AS requested_at,
           CAST(TO_TIMESTAMP_TZ(s.expected_datetime DEFAULT NULL ON CONVERSION ERROR,
                'YYYY-MM-DD HH24:MI:SSTZH') AT TIME ZONE 'UTC' AS TIMESTAMP) AS expected_at,
           CAST(TO_TIMESTAMP_TZ(s.updated_datetime DEFAULT NULL ON CONVERSION ERROR,
                'YYYY-MM-DD HH24:MI:SSTZH') AT TIME ZONE 'UTC' AS TIMESTAMP) AS updated_at,
           CAST(TO_TIMESTAMP_TZ(s.closed_datetime DEFAULT NULL ON CONVERSION ERROR,
                'YYYY-MM-DD HH24:MI:SSTZH') AT TIME ZONE 'UTC' AS TIMESTAMP) AS closed_at
    FROM stg_philly311_ext s
    LEFT JOIN service_requests x
           ON x.request_id = TO_NUMBER(s.service_request_id DEFAULT NULL ON CONVERSION ERROR)
    LEFT JOIN agencies ag
           ON ag.agency_name = REGEXP_REPLACE(TRIM(s.agency_responsible), '\s*-\s*', ' - ')
    LEFT JOIN service_types ty ON ty.service_name = TRIM(s.service_name)
    LEFT JOIN request_statuses st ON st.status_name = TRIM(s.status)
    LEFT JOIN areas ar ON ar.zipcode = SUBSTR(TRIM(s.zipcode),1,5);

  FUNCTION classify(r IN c_src%ROWTYPE) RETURN VARCHAR2 IS
  BEGIN
    IF r.req_id IS NULL THEN RETURN 'MISSING_OR_BAD_ID';
    ELSIF r.rn > 1 OR r.existing_id IS NOT NULL THEN RETURN 'DUPLICATE_ID';
    ELSIF r.requested_at IS NULL THEN RETURN 'BAD_REQUEST_DATE';
    ELSIF r.agency_id IS NULL THEN RETURN 'UNKNOWN_AGENCY';
    ELSIF r.service_type_id IS NULL THEN RETURN 'UNKNOWN_SERVICE';
    ELSIF r.status_id IS NULL THEN RETURN 'UNKNOWN_STATUS';
    ELSIF r.raw_closed IS NOT NULL AND r.closed_at IS NULL THEN RETURN 'BAD_CLOSED_DATE';
    ELSIF r.closed_at IS NOT NULL AND r.closed_at < r.requested_at THEN RETURN 'CLOSED_BEFORE_REQUEST';
    ELSIF TRIM(r.raw_status) = 'Closed' AND r.closed_at IS NULL THEN RETURN 'CLOSED_WITHOUT_DATE';
    ELSIF TRIM(r.raw_status) = 'Open' AND r.closed_at IS NOT NULL THEN RETURN 'OPEN_WITH_CLOSED_DATE';
    END IF;
    RETURN NULL;
  END classify;

  PROCEDURE run_load(p_user_id IN NUMBER) IS
    TYPE t_rows IS TABLE OF c_src%ROWTYPE;
    TYPE t_good IS TABLE OF service_requests%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE r_bad IS RECORD (src_id VARCHAR2(50), reason VARCHAR2(50), status VARCHAR2(50),
                          agency VARCHAR2(500), requested VARCHAR2(50), closed VARCHAR2(50));
    TYPE t_bad IS TABLE OF r_bad INDEX BY PLS_INTEGER;
    TYPE t_counts IS TABLE OF PLS_INTEGER INDEX BY VARCHAR2(50);
    v_rows t_rows; v_good t_good; v_bad t_bad; v_counts t_counts;
    v_run NUMBER; v_reason VARCHAR2(50); v_key VARCHAR2(50);
    v_read PLS_INTEGER := 0; v_loaded PLS_INTEGER := 0; v_rejected PLS_INTEGER := 0;
    v_ng PLS_INTEGER; v_nb PLS_INTEGER; v_n1 NUMBER; v_n2 NUMBER;
    v_t0 NUMBER := DBMS_UTILITY.GET_TIME;
  BEGIN
    SELECT COUNT(*) INTO v_n1 FROM agencies;
    SELECT COUNT(*) INTO v_n2 FROM service_types;
    IF v_n1 = 0 OR v_n2 = 0 THEN
      RAISE_APPLICATION_ERROR(-20010,
        'Reference tables are empty. Fill agencies, service types, statuses and areas before loading.');
    END IF;

    INSERT INTO load_runs (started_by) VALUES (p_user_id) RETURNING load_run_id INTO v_run;

    OPEN c_src;
    LOOP
      FETCH c_src BULK COLLECT INTO v_rows LIMIT c_batch;
      EXIT WHEN v_rows.COUNT = 0;
      v_good.DELETE; v_bad.DELETE; v_ng := 0; v_nb := 0;

      FOR i IN 1 .. v_rows.COUNT LOOP
        v_reason := classify(v_rows(i));
        IF v_reason IS NULL THEN
          v_ng := v_ng + 1;
          v_good(v_ng).request_id      := v_rows(i).req_id;
          v_good(v_ng).service_type_id := v_rows(i).service_type_id;
          v_good(v_ng).agency_id       := v_rows(i).agency_id;
          v_good(v_ng).status_id       := v_rows(i).status_id;
          v_good(v_ng).area_id         := v_rows(i).area_id;
          v_good(v_ng).status_notes    := v_rows(i).status_notes;
          v_good(v_ng).address         := v_rows(i).address;
          v_good(v_ng).lat             := v_rows(i).lat;
          v_good(v_ng).lon             := v_rows(i).lon;
          v_good(v_ng).media_url       := v_rows(i).media_url;
          v_good(v_ng).requested_at    := v_rows(i).requested_at;
          v_good(v_ng).expected_at     := v_rows(i).expected_at;
          v_good(v_ng).updated_at      := v_rows(i).updated_at;
          v_good(v_ng).closed_at       := v_rows(i).closed_at;
          IF v_rows(i).closed_at IS NOT NULL THEN
            v_good(v_ng).resolution_hours := ROUND(
              (CAST(v_rows(i).closed_at AS DATE) - CAST(v_rows(i).requested_at AS DATE)) * 24, 2);
          END IF;
        ELSE
          v_nb := v_nb + 1;
          v_bad(v_nb).src_id    := v_rows(i).src_id;
          v_bad(v_nb).reason    := v_reason;
          v_bad(v_nb).status    := v_rows(i).raw_status;
          v_bad(v_nb).agency    := SUBSTR(v_rows(i).raw_agency,1,500);
          v_bad(v_nb).requested := v_rows(i).raw_requested;
          v_bad(v_nb).closed    := v_rows(i).raw_closed;
          IF v_counts.EXISTS(v_reason) THEN v_counts(v_reason) := v_counts(v_reason) + 1;
          ELSE v_counts(v_reason) := 1; END IF;
        END IF;
      END LOOP;

      IF v_ng > 0 THEN
        FORALL i IN 1 .. v_ng
          INSERT INTO service_requests (request_id, service_type_id, agency_id, status_id, area_id,
                 status_notes, address, lat, lon, media_url, requested_at, expected_at,
                 updated_at, closed_at, resolution_hours)
          VALUES (v_good(i).request_id, v_good(i).service_type_id, v_good(i).agency_id,
                 v_good(i).status_id, v_good(i).area_id, v_good(i).status_notes, v_good(i).address,
                 v_good(i).lat, v_good(i).lon, v_good(i).media_url, v_good(i).requested_at,
                 v_good(i).expected_at, v_good(i).updated_at, v_good(i).closed_at,
                 v_good(i).resolution_hours);
      END IF;
      IF v_nb > 0 THEN
        FORALL i IN 1 .. v_nb
          INSERT INTO rejected_records (load_run_id, source_request_id, reject_reason,
                 raw_status, raw_agency, raw_requested, raw_closed)
          VALUES (v_run, v_bad(i).src_id, v_bad(i).reason, v_bad(i).status,
                 v_bad(i).agency, v_bad(i).requested, v_bad(i).closed);
      END IF;

      v_read := v_read + v_rows.COUNT;
      v_loaded := v_loaded + v_ng;
      v_rejected := v_rejected + v_nb;
    END LOOP;
    CLOSE c_src;

    UPDATE load_runs SET finished_at = SYSTIMESTAMP, rows_read = v_read,
           rows_loaded = v_loaded, rows_rejected = v_rejected
     WHERE load_run_id = v_run;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Load run ' || v_run || ' finished');
    DBMS_OUTPUT.PUT_LINE('Rows read from staging ... ' || v_read);
    DBMS_OUTPUT.PUT_LINE('Rows loaded ............. ' || v_loaded);
    DBMS_OUTPUT.PUT_LINE('Rows rejected ........... ' || v_rejected);
    v_key := v_counts.FIRST;
    WHILE v_key IS NOT NULL LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(v_key, 26, '.') || ' ' || v_counts(v_key));
      v_key := v_counts.NEXT(v_key);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Load finished in ' || ROUND((DBMS_UTILITY.GET_TIME - v_t0)/100) ||
                         ' s (BULK COLLECT LIMIT ' || c_batch || ', FORALL)');
  EXCEPTION
    WHEN OTHERS THEN
      IF c_src%ISOPEN THEN CLOSE c_src; END IF;
      ROLLBACK;
      RAISE;
  END run_load;
END pkg_load;
/

SELECT object_name, status FROM user_objects WHERE object_name = 'PKG_LOAD';