-- automation: what the database does by itself when something happens.
--   1. attendance_count_trg   keeps each session's attended_count
--   2. qr_code_expiry_trg     fills a new card's expiry date from QR_VALID_DAYS
--   3. material_shortage_trg  raises an alert when less is allocated than requested
--   4. session_closed_trg     on closing: low-turnout alert, and an alert for each
--                             resident who has now missed three sessions in a row
--   5. report_rejected_trg    tells the village when its report is sent back
-- (The reports module's lock triggers also block changes to reviewed sessions.)

CREATE TABLE alert (
  alert_id    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  kind        VARCHAR2(30) NOT NULL CONSTRAINT alert_kind_ck CHECK (kind IN
                ('LOW_TURNOUT', 'ABSENT_3_IN_A_ROW', 'MATERIAL_SHORTAGE', 'REPORT_REJECTED', 'FORECAST_LOW')),
  village_id  NUMBER REFERENCES village,
  district_id NUMBER REFERENCES district,
  session_id  NUMBER REFERENCES umuganda_session,
  resident_id NUMBER REFERENCES resident,
  message     VARCHAR2(400) NOT NULL,
  created_at  TIMESTAMP WITH TIME ZONE NOT NULL,
  status      VARCHAR2(10) DEFAULT 'OPEN' NOT NULL CONSTRAINT alert_status_ck CHECK (status IN ('OPEN', 'SEEN'))
);
CREATE INDEX alert_village_ix ON alert (village_id, status);
CREATE INDEX alert_district_ix ON alert (district_id, kind);

CREATE OR REPLACE PACKAGE alert_pkg AS
  -- Share of expected residents below which a session counts as low turnout.
  c_low_turnout CONSTANT NUMBER := 0.6;
  PROCEDURE raise_alert(p_kind VARCHAR2, p_message VARCHAR2, p_village_id NUMBER DEFAULT NULL,
                        p_session_id NUMBER DEFAULT NULL, p_resident_id NUMBER DEFAULT NULL,
                        p_district_id NUMBER DEFAULT NULL);
  -- Called by session_closed_trg after the statement that closed the session.
  PROCEDURE on_session_closed(p_session_id NUMBER);
END alert_pkg;
/

CREATE OR REPLACE PACKAGE BODY alert_pkg AS
  PROCEDURE raise_alert(p_kind VARCHAR2, p_message VARCHAR2, p_village_id NUMBER DEFAULT NULL,
                        p_session_id NUMBER DEFAULT NULL, p_resident_id NUMBER DEFAULT NULL,
                        p_district_id NUMBER DEFAULT NULL) IS
    v_district NUMBER := p_district_id;
  BEGIN
    IF v_district IS NULL AND p_village_id IS NOT NULL THEN
      SELECT s.district_id INTO v_district
        FROM village v JOIN cell c ON c.cell_id = v.cell_id JOIN sector s ON s.sector_id = c.sector_id
       WHERE v.village_id = p_village_id;
    END IF;
    INSERT INTO alert (kind, village_id, district_id, session_id, resident_id, message, created_at)
    VALUES (p_kind, p_village_id, v_district, p_session_id, p_resident_id, SUBSTR(p_message, 1, 400), clock_pkg.now);
  END;

  PROCEDURE on_session_closed(p_session_id NUMBER) IS
    s          umuganda_session%ROWTYPE;
    v_expected NUMBER;
  BEGIN
    SELECT * INTO s FROM umuganda_session WHERE session_id = p_session_id;
    SELECT COUNT(*) INTO v_expected FROM resident
     WHERE village_id = s.village_id AND is_active = 'Y' AND registered_on <= s.session_date;
    IF v_expected > 0 AND s.attended_count < c_low_turnout * v_expected THEN
      raise_alert('LOW_TURNOUT', 'Only ' || s.attended_count || ' of ' || v_expected
                  || ' residents attended on ' || TO_CHAR(s.session_date, 'YYYY-MM-DD') || '.',
                  s.village_id, s.session_id);
    END IF;

    -- Residents whose last three closed sessions were all missed, and who had
    -- not already been flagged for this run of absences (the 4th-last was attended,
    -- or there is no 4th-last).
    FOR r IN (
      WITH recent AS (
        SELECT re.resident_id, re.full_name, us.session_date,
               CASE WHEN a.resident_id IS NULL THEN 0 ELSE 1 END AS came,
               ROW_NUMBER() OVER (PARTITION BY re.resident_id ORDER BY us.session_date DESC) AS k
          FROM resident re
          JOIN umuganda_session us
            ON us.village_id = re.village_id AND us.status = 'CLOSED' AND us.session_date >= re.registered_on
          LEFT JOIN attendance a ON a.session_id = us.session_id AND a.resident_id = re.resident_id
         WHERE re.village_id = s.village_id AND re.is_active = 'Y' AND us.session_date <= s.session_date)
      SELECT resident_id, MAX(full_name) full_name
        FROM recent
       GROUP BY resident_id
      HAVING SUM(CASE WHEN k <= 3 THEN came END) = 0
         AND COUNT(CASE WHEN k <= 3 THEN 1 END) = 3
         AND NVL(MAX(CASE WHEN k = 4 THEN came END), 1) = 1) LOOP
      raise_alert('ABSENT_3_IN_A_ROW', r.full_name || ' has missed three Umuganda sessions in a row.',
                  s.village_id, s.session_id, r.resident_id);
    END LOOP;
  END;
END alert_pkg;
/

-- 1. Running total of attendance on the session row.
CREATE OR REPLACE TRIGGER attendance_count_trg
AFTER INSERT OR DELETE ON attendance FOR EACH ROW
DECLARE
  v_delta NUMBER := CASE WHEN INSERTING THEN 1 ELSE -1 END;
BEGIN
  UPDATE umuganda_session
     SET attended_count = attended_count + v_delta
   WHERE session_id = COALESCE(:new.session_id, :old.session_id);
END;
/

-- 2. A new card's expiry date is computed, never typed.
CREATE OR REPLACE TRIGGER qr_code_expiry_trg
BEFORE INSERT ON qr_code FOR EACH ROW
DECLARE
  v_days NUMBER;
BEGIN
  IF :new.expires_on IS NULL THEN
    SELECT TO_NUMBER(value) INTO v_days FROM app_setting WHERE name = 'QR_VALID_DAYS';
    :new.expires_on := :new.issued_on + v_days;
  END IF;
END;
/

-- 3. Shortage alert when a session gets less than it asked for.
CREATE OR REPLACE TRIGGER material_shortage_trg
AFTER INSERT OR UPDATE ON session_material FOR EACH ROW
WHEN (new.qty_requested > new.qty_allocated)
DECLARE
  v_village NUMBER;
  v_name    material.name%TYPE;
BEGIN
  IF UPDATING AND :old.qty_requested > :old.qty_allocated THEN
    RETURN;  -- already alerted for this session and material
  END IF;
  SELECT village_id INTO v_village FROM umuganda_session WHERE session_id = :new.session_id;
  SELECT name INTO v_name FROM material WHERE material_id = :new.material_id;
  alert_pkg.raise_alert('MATERIAL_SHORTAGE',
    v_name || ': requested ' || :new.qty_requested || ', allocated ' || :new.qty_allocated
    || ' (short by ' || (:new.qty_requested - :new.qty_allocated) || ').', v_village, :new.session_id);
END;
/

-- 4. Closing a session. Compound, because the checks read umuganda_session,
--    the table being changed: they run once the statement is complete.
CREATE OR REPLACE TRIGGER session_closed_trg
FOR UPDATE OF status ON umuganda_session
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER;
  g_closed t_ids := t_ids();

  AFTER EACH ROW IS
  BEGIN
    IF :new.status = 'CLOSED' AND :old.status <> 'CLOSED' THEN
      g_closed.EXTEND;
      g_closed(g_closed.COUNT) := :new.session_id;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
  BEGIN
    FOR i IN 1 .. g_closed.COUNT LOOP
      alert_pkg.on_session_closed(g_closed(i));
    END LOOP;
    g_closed.DELETE;
  END AFTER STATEMENT;
END session_closed_trg;
/

-- 5. A rejected report goes back to the village with the reason.
CREATE OR REPLACE TRIGGER report_rejected_trg
AFTER UPDATE OF status ON session_report FOR EACH ROW
WHEN (new.status = 'REJECTED')
DECLARE
  v_village NUMBER;
BEGIN
  SELECT village_id INTO v_village FROM umuganda_session WHERE session_id = :new.session_id;
  alert_pkg.raise_alert('REPORT_REJECTED',
    'Report for session ' || :new.session_id || ' was sent back: ' || NVL(:new.review_note, 'no reason given'),
    v_village, :new.session_id);
END;
/
