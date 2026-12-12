-- invariants: statements that must hold for any data the system lets in, each
-- written as a query returning the rows that break it. The tests run all of
-- them after every scenario and after every random step; run them on a live
-- database at any time with  inv_pkg.check_all.

CREATE TABLE inv_check (
  name        VARCHAR2(40) PRIMARY KEY,
  module      VARCHAR2(20) NOT NULL,
  description VARCHAR2(300) NOT NULL,
  -- Must SELECT one text column per violating row.
  violations  CLOB NOT NULL
);

CREATE TABLE inv_result (
  run_id     NUMBER NOT NULL,
  name       VARCHAR2(40) NOT NULL,
  violations NUMBER NOT NULL,
  sample     VARCHAR2(400),
  checked_at TIMESTAMP WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT inv_result_pk PRIMARY KEY (run_id, name)
);
CREATE SEQUENCE inv_run_seq;

-------------------------------------------------------------------- geo
INSERT INTO inv_check VALUES ('GEO_STAGING_CONSERVED', 'geo',
 'Every raw village line is staged once and is either accepted or rejected with a reason; nothing is left pending.',
 q'[SELECT 'raw ' || raw_n || ' staged ' || staged_n AS key
      FROM (SELECT (SELECT COUNT(*) FROM ext_village) raw_n, (SELECT COUNT(*) FROM stg_village) staged_n FROM dual)
     WHERE raw_n <> staged_n
    UNION ALL
    SELECT 'line ' || line_no FROM stg_village WHERE verdict = 'PENDING'
    UNION ALL
    SELECT 'line ' || s.line_no FROM stg_village s
     WHERE CASE WHEN s.verdict = 'REJECTED' THEN 1 ELSE 0 END
        <> (SELECT COUNT(*) FROM stg_reject r WHERE r.source = 'VILLAGES' AND r.line_no = s.line_no)]');

INSERT INTO inv_check VALUES ('GEO_ACCEPTED_ARE_VILLAGES', 'geo',
 'Accepted staging rows and village rows are the same set.',
 q'[SELECT 'accepted ' || acc || ' villages ' || vil AS key
      FROM (SELECT (SELECT COUNT(*) FROM stg_village WHERE verdict = 'ACCEPTED') acc,
                   (SELECT COUNT(*) FROM village) vil FROM dual)
     WHERE acc <> vil]');

INSERT INTO inv_check VALUES ('GEO_NO_EMPTY_AREAS', 'geo',
 'Every province, district, sector and cell contains at least one village.',
 q'[SELECT 'cell ' || c.cell_id FROM cell c WHERE NOT EXISTS (SELECT 1 FROM village v WHERE v.cell_id = c.cell_id)
    UNION ALL SELECT 'sector ' || s.sector_id FROM sector s WHERE NOT EXISTS (SELECT 1 FROM cell c WHERE c.sector_id = s.sector_id)
    UNION ALL SELECT 'district ' || d.district_id FROM district d WHERE NOT EXISTS (SELECT 1 FROM sector s WHERE s.district_id = d.district_id)
    UNION ALL SELECT 'province ' || p.province_id FROM province p WHERE NOT EXISTS (SELECT 1 FROM district d WHERE d.province_id = p.province_id)]');

INSERT INTO inv_check VALUES ('GEO_PLACES_CONSERVED', 'geo',
 'Every raw place is accepted (locating exactly one village) or rejected with a reason; each located village has one accepted place.',
 q'[SELECT 'line ' || s.line_no FROM stg_place s
     WHERE s.verdict = 'PENDING'
        OR CASE WHEN s.verdict = 'REJECTED' THEN 1 ELSE 0 END
           <> (SELECT COUNT(*) FROM stg_reject r WHERE r.source = 'PLACES' AND r.line_no = s.line_no)
        OR (s.verdict = 'ACCEPTED' AND s.village_id IS NULL)
    UNION ALL
    SELECT 'village ' || v.village_id FROM village v
     WHERE v.location_source LIKE 'OSM %'
       AND (SELECT COUNT(*) FROM stg_place p WHERE p.village_id = v.village_id AND p.verdict = 'ACCEPTED') <> 1]');

------------------------------------------------------------------- identity
INSERT INTO inv_check VALUES ('ONE_ACTIVE_QR', 'identity',
 'A resident holds at most one active QR code, and every token is unique.',
 q'[SELECT 'resident ' || resident_id FROM qr_code WHERE status = 'ACTIVE' GROUP BY resident_id HAVING COUNT(*) > 1
    UNION ALL SELECT 'token ' || token FROM qr_code GROUP BY token HAVING COUNT(*) > 1]');

INSERT INTO inv_check VALUES ('ONE_ACTIVE_LEADER', 'identity',
 'A village has at most one active leader.',
 q'[SELECT 'village ' || village_id FROM app_user WHERE role = 'VILLAGE_LEADER' AND is_active = 'Y'
     GROUP BY village_id HAVING COUNT(*) > 1]');

INSERT INTO inv_check VALUES ('LINKED_ACCOUNT_SAME_VILLAGE', 'identity',
 'An account linked to a resident is a resident or leader account of the same village.',
 q'[SELECT 'resident ' || r.resident_id FROM resident r JOIN app_user u ON u.user_id = r.user_id
     WHERE u.role NOT IN ('RESIDENT', 'VILLAGE_LEADER') OR u.village_id <> r.village_id]');

INSERT INTO inv_check VALUES ('NATIONAL_ID_CONSISTENT', 'identity',
 'Every national ID agrees with the birth year and gender it encodes.',
 q'[SELECT 'resident ' || resident_id FROM resident
     WHERE identity_pkg.national_id_problem(national_id, gender, birth_date) IS NOT NULL]');

------------------------------------------------------------------- sessions
INSERT INTO inv_check VALUES ('SCAN_ON_SESSION_DATE', 'sessions',
 'Rule 3: every scan happened on the session date (Kigali time) while the session was open.',
 q'[SELECT 'session ' || a.session_id || ' resident ' || a.resident_id
      FROM attendance a JOIN umuganda_session s ON s.session_id = a.session_id
     WHERE TRUNC(CAST(a.scanned_at AT TIME ZONE 'Africa/Kigali' AS DATE)) <> s.session_date
        OR s.status = 'PLANNED'
        OR a.scanned_at < s.opened_at
        OR a.scanned_at > NVL(s.closed_at, a.scanned_at)]');

INSERT INTO inv_check VALUES ('SCANNED_BY_VILLAGE_LEADER', 'sessions',
 'Rule 2: every scan was made by a leader of that session''s village.',
 q'[SELECT 'session ' || a.session_id || ' resident ' || a.resident_id
      FROM attendance a
      JOIN umuganda_session s ON s.session_id = a.session_id
      JOIN app_user u ON u.user_id = a.scanned_by
     WHERE u.role <> 'VILLAGE_LEADER' OR u.village_id <> s.village_id]');

INSERT INTO inv_check VALUES ('ATTENDEE_IN_VILLAGE', 'sessions',
 'Only residents of the session''s village, registered by that day, are recorded.',
 q'[SELECT 'session ' || a.session_id || ' resident ' || a.resident_id
      FROM attendance a
      JOIN umuganda_session s ON s.session_id = a.session_id
      JOIN resident r ON r.resident_id = a.resident_id
     WHERE r.village_id <> s.village_id OR r.registered_on > s.session_date]');

INSERT INTO inv_check VALUES ('QR_VALID_AT_SCAN', 'sessions',
 'Rule 4: the QR code used belonged to the resident and was in date on the session day.',
 q'[SELECT 'session ' || a.session_id || ' resident ' || a.resident_id
      FROM attendance a
      JOIN umuganda_session s ON s.session_id = a.session_id
      JOIN qr_code q ON q.qr_id = a.qr_id
     WHERE q.resident_id <> a.resident_id
        OR s.session_date < q.issued_on
        OR s.session_date >= q.expires_on]');

INSERT INTO inv_check VALUES ('MATERIAL_WITHIN_ALLOCATION', 'sessions',
 'Rule 5: no session used more of a material than it was allocated.',
 q'[SELECT 'session ' || session_id || ' material ' || material_id
      FROM session_material WHERE qty_used > qty_allocated OR LEAST(qty_used, qty_allocated, qty_requested) < 0]');

INSERT INTO inv_check VALUES ('TASK_DONE_AFTER_OPEN', 'sessions',
 'A task is only completed or not done in a session that was opened.',
 q'[SELECT 'task ' || t.task_id FROM session_task t JOIN umuganda_session s ON s.session_id = t.session_id
     WHERE t.status <> 'PLANNED' AND s.status = 'PLANNED']');

-------------------------------------------------------------------- reports
INSERT INTO inv_check VALUES ('REPORT_COMPLETE', 'reports',
 'Rule 6: a submitted or approved report belongs to a closed session with attendance, a task and materials.',
 q'[SELECT 'session ' || rp.session_id FROM session_report rp JOIN umuganda_session s ON s.session_id = rp.session_id
     WHERE rp.status IN ('SUBMITTED', 'APPROVED')
       AND (s.status <> 'CLOSED'
            OR NOT EXISTS (SELECT 1 FROM attendance a WHERE a.session_id = s.session_id)
            OR NOT EXISTS (SELECT 1 FROM session_task t WHERE t.session_id = s.session_id)
            OR NOT EXISTS (SELECT 1 FROM session_material m WHERE m.session_id = s.session_id))]');

INSERT INTO inv_check VALUES ('REPORT_FROZEN', 'reports',
 'Rule 6: nothing in a session is recorded after its report was last submitted.',
 q'[SELECT 'session ' || rp.session_id FROM session_report rp
     WHERE rp.status IN ('SUBMITTED', 'APPROVED')
       AND (EXISTS (SELECT 1 FROM attendance a WHERE a.session_id = rp.session_id AND a.scanned_at > rp.submitted_at)
         OR EXISTS (SELECT 1 FROM session_task t WHERE t.session_id = rp.session_id AND t.recorded_at > rp.submitted_at)
         OR EXISTS (SELECT 1 FROM session_challenge c WHERE c.session_id = rp.session_id AND c.recorded_at > rp.submitted_at))]');

INSERT INTO inv_check VALUES ('REVIEWER_IN_AREA', 'reports',
 'Reports are submitted by the village leader and reviewed by an officer over that village.',
 q'[SELECT 'session ' || rp.session_id FROM session_report rp
      JOIN umuganda_session s ON s.session_id = rp.session_id
      JOIN v_village_geo g ON g.village_id = s.village_id
      JOIN app_user sub ON sub.user_id = rp.submitted_by
      LEFT JOIN app_user rev ON rev.user_id = rp.reviewed_by
     WHERE sub.role <> 'VILLAGE_LEADER' OR sub.village_id <> s.village_id
        OR (rp.reviewed_by IS NOT NULL
            AND (rev.role <> 'AREA_OFFICER'
                 OR NOT (NVL(rev.district_id, -1) = g.district_id OR NVL(rev.sector_id, -1) = g.sector_id)))]');

------------------------------------------------------------------- analytics
INSERT INTO inv_check VALUES ('RATE_BOUNDED', 'analytics',
 'At every level, attended never exceeds expected, so rates stay within 0-100%.',
 q'[SELECT area_level || ' ' || NVL(village, NVL(cell, NVL(sector, NVL(district, 'Rwanda')))) || ' ' || TO_CHAR(month, 'YYYY-MM')
      FROM v_attendance_rate WHERE attended > expected OR rate_pct NOT BETWEEN 0 AND 100]');

INSERT INTO inv_check VALUES ('ROLLUP_ADDS_UP', 'analytics',
 'Each area''s attended and expected counts equal the sums of the areas inside it.',
 -- The rollup is computed once, then each area is joined to the sum of its children.
 q'[WITH r AS (SELECT /*+ MATERIALIZE */ month, area_level, district, attended, expected,
                     CASE area_level WHEN 'VILLAGE' THEN village_id WHEN 'CELL' THEN cell_id
                                     WHEN 'SECTOR' THEN sector_id WHEN 'DISTRICT' THEN district_id ELSE 0 END AS area_id,
                     CASE area_level WHEN 'VILLAGE' THEN 'CELL' WHEN 'CELL' THEN 'SECTOR'
                                     WHEN 'SECTOR' THEN 'DISTRICT' WHEN 'DISTRICT' THEN 'COUNTRY' END AS parent_level,
                     CASE area_level WHEN 'VILLAGE' THEN cell_id WHEN 'CELL' THEN sector_id
                                     WHEN 'SECTOR' THEN district_id ELSE 0 END AS parent_id
                FROM v_attendance_rate),
          inside AS (SELECT month, parent_level, parent_id, SUM(attended) AS attended, SUM(expected) AS expected
                       FROM r WHERE parent_level IS NOT NULL GROUP BY month, parent_level, parent_id)
     SELECT p.area_level || ' ' || p.month || ' ' || NVL(p.district, 'Rwanda')
       FROM r p LEFT JOIN inside i
         ON i.month = p.month AND i.parent_level = p.area_level AND i.parent_id = p.area_id
      WHERE p.area_level <> 'VILLAGE'
        AND (i.month IS NULL OR i.attended <> p.attended OR i.expected <> p.expected)]');

INSERT INTO inv_check VALUES ('STREAKS_ARE_REAL', 'analytics',
 'Every reported streak covers at least three closed sessions, none of which the resident attended.',
 q'[SELECT 'resident ' || m.resident_id FROM v_missed_streak m
     WHERE m.missed_in_row < 3
        OR m.missed_in_row <> (SELECT COUNT(*) FROM v_resident_session rs
                                WHERE rs.resident_id = m.resident_id
                                  AND rs.session_date BETWEEN m.first_missed AND m.last_missed)
        OR EXISTS (SELECT 1 FROM v_resident_session rs
                    WHERE rs.resident_id = m.resident_id AND rs.attended = 'Y'
                      AND rs.session_date BETWEEN m.first_missed AND m.last_missed)]');

INSERT INTO inv_check VALUES ('FORECAST_BOUNDED', 'analytics',
 'Forecast attendance lies between 0 and the district''s active residents.',
 q'[SELECT district FROM v_attendance_forecast
     WHERE expected_attendees NOT BETWEEN 0 AND active_residents OR forecast_rate_pct NOT BETWEEN 0 AND 100]');

----------------------------------------------------------------- automation
INSERT INTO inv_check VALUES ('ATTENDED_COUNT_MATCHES', 'automation',
 'Each session''s attended_count (kept by trigger) equals its attendance rows.',
 q'[SELECT 'session ' || s.session_id FROM umuganda_session s
     WHERE s.attended_count <> (SELECT COUNT(*) FROM attendance a WHERE a.session_id = s.session_id)]');

INSERT INTO inv_check VALUES ('SHORTAGE_ALERTED', 'automation',
 'Every session material with less allocated than requested has a shortage alert.',
 q'[SELECT 'session ' || sm.session_id || ' material ' || sm.material_id FROM session_material sm
     WHERE sm.qty_requested > sm.qty_allocated
       AND NOT EXISTS (SELECT 1 FROM alert a WHERE a.kind = 'MATERIAL_SHORTAGE' AND a.session_id = sm.session_id)]');

INSERT INTO inv_check VALUES ('QR_EXPIRY_AFTER_ISSUE', 'automation',
 'Every card has an expiry date after its issue date (filled by trigger).',
 q'[SELECT 'qr ' || qr_id FROM qr_code WHERE expires_on IS NULL OR expires_on <= issued_on]');

INSERT INTO inv_check VALUES ('ABSENCE_ALERT_JUSTIFIED', 'automation',
 'An absent-three-times alert names a resident who missed that session and the two closed sessions before it.',
 q'[SELECT 'alert ' || al.alert_id FROM alert al
     WHERE al.kind = 'ABSENT_3_IN_A_ROW'
       AND 3 <> (SELECT COUNT(*) FROM (
                   SELECT rs.attended FROM v_resident_session rs JOIN umuganda_session s0 ON s0.session_id = al.session_id
                    WHERE rs.resident_id = al.resident_id AND rs.session_date <= s0.session_date
                    ORDER BY rs.session_date DESC FETCH FIRST 3 ROWS ONLY) WHERE attended = 'N')]');

-------------------------------------------------------------------- history
INSERT INTO inv_check VALUES ('DECISIONS_IN_HISTORY', 'history',
 'Every reviewed report has a history row by the reviewing officer, and every closed session one for its closing.',
 q'[SELECT 'report ' || rp.session_id FROM session_report rp
     WHERE rp.reviewed_by IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM change_history h WHERE h.table_name = 'SESSION_REPORT'
                          AND h.row_key = TO_CHAR(rp.session_id) AND h.actor_id = rp.reviewed_by)
    UNION ALL
    SELECT 'session ' || s.session_id FROM umuganda_session s
     WHERE s.status = 'CLOSED'
       AND NOT EXISTS (SELECT 1 FROM change_history h WHERE h.table_name = 'UMUGANDA_SESSION'
                          AND h.row_key = TO_CHAR(s.session_id) AND h.details LIKE '%status: OPEN -> CLOSED%')]');

INSERT INTO inv_check VALUES ('TOKENS_NOT_IN_HISTORY', 'history',
 'No QR token is ever copied into the change history.',
 q'[SELECT 'history ' || h.history_id FROM change_history h
     WHERE h.table_name = 'QR_CODE' AND h.details LIKE '%UMG1-%']');

------------------------------------------------------------------- forecast
INSERT INTO inv_check VALUES ('FORECAST_TABLE_SOUND', 'forecast',
 'Stored forecasts use the method with the lower backtest error, and lie within 0 and the active residents.',
 q'[SELECT d.name FROM attendance_forecast f JOIN district d ON d.district_id = f.district_id
     WHERE f.expected_attendees NOT BETWEEN 0 AND f.active_residents
        OR f.chosen_rate NOT BETWEEN 0 AND 1
        OR (f.linear_mae IS NOT NULL AND f.chosen_method = 'LINEAR' AND f.linear_mae >= f.ma3_mae)
        OR (f.linear_mae IS NOT NULL AND f.chosen_method = 'MA3' AND f.linear_mae < f.ma3_mae)]');

INSERT INTO inv_check VALUES ('FORECAST_ALERTS_MATCH', 'forecast',
 'Open FORECAST_LOW alerts are exactly the districts the current forecast puts under 70%, one each.',
 q'[SELECT 'district ' || NVL(a.district_id, f.district_id)
      FROM (SELECT district_id, COUNT(*) n FROM alert WHERE kind = 'FORECAST_LOW' AND status = 'OPEN' GROUP BY district_id) a
      FULL JOIN (SELECT district_id FROM attendance_forecast WHERE chosen_rate < 0.7) f ON f.district_id = a.district_id
     WHERE a.district_id IS NULL OR f.district_id IS NULL OR a.n > 1]');

----------------------------------------------------------------------- core
INSERT INTO inv_check VALUES ('DENIALS_EXPLAINED', 'core',
 'Every refused action in the audit log carries a message.',
 q'[SELECT 'audit ' || audit_id FROM audit_log WHERE outcome = 'DENIED' AND message IS NULL]');
COMMIT;

CREATE OR REPLACE PACKAGE inv_pkg AS
  -- Number of violations of one invariant; fills p_sample with a few keys.
  FUNCTION count_violations(p_name VARCHAR2, p_sample OUT VARCHAR2) RETURN NUMBER;

  -- Runs every invariant (or one module's), stores the results under a new
  -- run id, prints failures and returns how many invariants failed.
  FUNCTION check_all(p_module VARCHAR2 DEFAULT NULL, p_quiet BOOLEAN DEFAULT FALSE) RETURN NUMBER;

  -- Raises if any invariant fails; for tests.
  PROCEDURE assert_all(p_module VARCHAR2 DEFAULT NULL, p_context VARCHAR2 DEFAULT NULL);
END inv_pkg;
/

CREATE OR REPLACE PACKAGE BODY inv_pkg AS
  FUNCTION count_violations(p_name VARCHAR2, p_sample OUT VARCHAR2) RETURN NUMBER IS
    v_sql   CLOB;
    v_count NUMBER;
  BEGIN
    SELECT violations INTO v_sql FROM inv_check WHERE name = p_name;
    -- The CTE column list names the first column KEY whatever the query called it.
    -- All violations are counted; only the first ten are listed, so a mass
    -- corruption is reported rather than overflowing the sample text.
    EXECUTE IMMEDIATE 'WITH v (key) AS (' || v_sql || ') '
                   || 'SELECT (SELECT COUNT(*) FROM v), '
                   || '(SELECT SUBSTR(LISTAGG(SUBSTR(key, 1, 60), ''; '') WITHIN GROUP (ORDER BY key), 1, 400) '
                   || ' FROM (SELECT key FROM v ORDER BY key FETCH FIRST 10 ROWS ONLY)) FROM dual'
      INTO v_count, p_sample;
    RETURN v_count;
  END;

  FUNCTION check_all(p_module VARCHAR2 DEFAULT NULL, p_quiet BOOLEAN DEFAULT FALSE) RETURN NUMBER IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_run    NUMBER := inv_run_seq.NEXTVAL;
    v_count  NUMBER;
    v_sample VARCHAR2(400);
    v_failed NUMBER := 0;
  BEGIN
    FOR c IN (SELECT name FROM inv_check WHERE p_module IS NULL OR module = p_module ORDER BY module, name) LOOP
      v_count := count_violations(c.name, v_sample);
      INSERT INTO inv_result (run_id, name, violations, sample) VALUES (v_run, c.name, v_count, v_sample);
      IF v_count > 0 THEN
        v_failed := v_failed + 1;
        DBMS_OUTPUT.PUT_LINE('  INVARIANT BROKEN ' || c.name || ' (' || v_count || '): ' || v_sample);
      ELSIF NOT p_quiet THEN
        DBMS_OUTPUT.PUT_LINE('  ok ' || c.name);
      END IF;
    END LOOP;
    COMMIT;
    RETURN v_failed;
  END;

  PROCEDURE assert_all(p_module VARCHAR2 DEFAULT NULL, p_context VARCHAR2 DEFAULT NULL) IS
    v_failed   NUMBER := 0;
    v_count    NUMBER;
    v_sample   VARCHAR2(400);
    v_first    VARCHAR2(500);
  BEGIN
    -- Not autonomous: sees the caller's uncommitted changes.
    FOR c IN (SELECT name FROM inv_check WHERE p_module IS NULL OR module = p_module ORDER BY module, name) LOOP
      v_count := count_violations(c.name, v_sample);
      IF v_count > 0 THEN
        v_failed := v_failed + 1;
        v_first := NVL(v_first, c.name || ': ' || v_sample);
      END IF;
    END LOOP;
    IF v_failed > 0 THEN
      raise_application_error(-20099, v_failed || ' invariant(s) broken'
        || CASE WHEN p_context IS NOT NULL THEN ' after ' || p_context END || '; first: ' || v_first);
    END IF;
  END;
END inv_pkg;
/
