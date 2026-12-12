-- history: every important change, who made it, what changed and when.
-- Row triggers write old -> new values for the columns that matter. The actor
-- is the account the current package call acts as (sec_pkg.current_actor);
-- changes made outside the packages are still recorded with the database user.

CREATE TABLE change_history (
  history_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  changed_at TIMESTAMP WITH TIME ZONE NOT NULL,
  actor_id   NUMBER,
  db_user    VARCHAR2(128) NOT NULL,
  table_name VARCHAR2(30) NOT NULL,
  row_key    VARCHAR2(100) NOT NULL,
  operation  VARCHAR2(6) NOT NULL CONSTRAINT history_op_ck CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
  details    VARCHAR2(2000)
);
CREATE INDEX history_row_ix ON change_history (table_name, row_key);
CREATE INDEX history_actor_ix ON change_history (actor_id, changed_at);

CREATE OR REPLACE PACKAGE hist_pkg AS
  -- Appends "name: old -> new" to p_details when the two differ.
  PROCEDURE diff(p_details IN OUT VARCHAR2, p_name VARCHAR2, p_old VARCHAR2, p_new VARCHAR2);
  PROCEDURE record(p_table VARCHAR2, p_key VARCHAR2, p_op VARCHAR2, p_details VARCHAR2);
END hist_pkg;
/

CREATE OR REPLACE PACKAGE BODY hist_pkg AS
  PROCEDURE diff(p_details IN OUT VARCHAR2, p_name VARCHAR2, p_old VARCHAR2, p_new VARCHAR2) IS
  BEGIN
    IF (p_old IS NULL AND p_new IS NOT NULL) OR (p_old IS NOT NULL AND p_new IS NULL) OR p_old <> p_new THEN
      p_details := SUBSTR(p_details || CASE WHEN p_details IS NOT NULL THEN '; ' END
                          || p_name || ': ' || NVL(p_old, '(empty)') || ' -> ' || NVL(p_new, '(empty)'), 1, 2000);
    END IF;
  END;

  PROCEDURE record(p_table VARCHAR2, p_key VARCHAR2, p_op VARCHAR2, p_details VARCHAR2) IS
  BEGIN
    IF p_op = 'UPDATE' AND p_details IS NULL THEN
      RETURN;  -- nothing that matters changed
    END IF;
    INSERT INTO change_history (changed_at, actor_id, db_user, table_name, row_key, operation, details)
    VALUES (clock_pkg.now, sec_pkg.current_actor, USER, p_table, p_key, p_op, p_details);
  END;
END hist_pkg;
/

CREATE OR REPLACE TRIGGER app_user_hist_trg
AFTER INSERT OR UPDATE OR DELETE ON app_user FOR EACH ROW
DECLARE d VARCHAR2(2000);
BEGIN
  hist_pkg.diff(d, 'username', :old.username, :new.username);
  hist_pkg.diff(d, 'role', :old.role, :new.role);
  hist_pkg.diff(d, 'is_active', :old.is_active, :new.is_active);
  hist_pkg.diff(d, 'village_id', :old.village_id, :new.village_id);
  hist_pkg.diff(d, 'sector_id', :old.sector_id, :new.sector_id);
  hist_pkg.diff(d, 'district_id', :old.district_id, :new.district_id);
  hist_pkg.record('APP_USER', COALESCE(:new.user_id, :old.user_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END, d);
END;
/

CREATE OR REPLACE TRIGGER resident_hist_trg
AFTER INSERT OR UPDATE OR DELETE ON resident FOR EACH ROW
DECLARE d VARCHAR2(2000);
BEGIN
  hist_pkg.diff(d, 'full_name', :old.full_name, :new.full_name);
  hist_pkg.diff(d, 'village_id', :old.village_id, :new.village_id);
  hist_pkg.diff(d, 'is_active', :old.is_active, :new.is_active);
  hist_pkg.diff(d, 'user_id', :old.user_id, :new.user_id);
  hist_pkg.record('RESIDENT', COALESCE(:new.resident_id, :old.resident_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END, d);
END;
/

CREATE OR REPLACE TRIGGER qr_code_hist_trg
AFTER INSERT OR UPDATE OR DELETE ON qr_code FOR EACH ROW
DECLARE d VARCHAR2(2000);
BEGIN
  -- The token itself is never copied into the history.
  hist_pkg.diff(d, 'resident_id', :old.resident_id, :new.resident_id);
  hist_pkg.diff(d, 'status', :old.status, :new.status);
  hist_pkg.diff(d, 'expires_on', TO_CHAR(:old.expires_on, 'YYYY-MM-DD'), TO_CHAR(:new.expires_on, 'YYYY-MM-DD'));
  hist_pkg.record('QR_CODE', COALESCE(:new.qr_id, :old.qr_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END, d);
END;
/

CREATE OR REPLACE TRIGGER session_hist_trg
AFTER INSERT OR UPDATE OR DELETE ON umuganda_session FOR EACH ROW
DECLARE d VARCHAR2(2000);
BEGIN
  -- attended_count is a running total kept by a trigger: not a decision.
  hist_pkg.diff(d, 'village_id', :old.village_id, :new.village_id);
  hist_pkg.diff(d, 'session_date', TO_CHAR(:old.session_date, 'YYYY-MM-DD'), TO_CHAR(:new.session_date, 'YYYY-MM-DD'));
  hist_pkg.diff(d, 'status', :old.status, :new.status);
  hist_pkg.record('UMUGANDA_SESSION', COALESCE(:new.session_id, :old.session_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END, d);
END;
/

CREATE OR REPLACE TRIGGER report_hist_trg
AFTER INSERT OR UPDATE OR DELETE ON session_report FOR EACH ROW
DECLARE d VARCHAR2(2000);
BEGIN
  hist_pkg.diff(d, 'status', :old.status, :new.status);
  hist_pkg.diff(d, 'reviewed_by', :old.reviewed_by, :new.reviewed_by);
  hist_pkg.diff(d, 'review_note', :old.review_note, :new.review_note);
  hist_pkg.record('SESSION_REPORT', COALESCE(:new.session_id, :old.session_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END, d);
END;
/

CREATE OR REPLACE TRIGGER material_hist_trg
AFTER INSERT OR UPDATE OR DELETE ON session_material FOR EACH ROW
DECLARE d VARCHAR2(2000);
BEGIN
  hist_pkg.diff(d, 'requested', :old.qty_requested, :new.qty_requested);
  hist_pkg.diff(d, 'allocated', :old.qty_allocated, :new.qty_allocated);
  hist_pkg.diff(d, 'used', :old.qty_used, :new.qty_used);
  hist_pkg.record('SESSION_MATERIAL',
                  COALESCE(:new.session_id, :old.session_id) || '/' || COALESCE(:new.material_id, :old.material_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END, d);
END;
/

CREATE OR REPLACE TRIGGER task_hist_trg
AFTER INSERT OR UPDATE OR DELETE ON session_task FOR EACH ROW
DECLARE d VARCHAR2(2000);
BEGIN
  hist_pkg.diff(d, 'category', :old.category, :new.category);
  hist_pkg.diff(d, 'status', :old.status, :new.status);
  hist_pkg.record('SESSION_TASK', COALESCE(:new.task_id, :old.task_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END, d);
END;
/

-- Scans carry who and when in the row itself; only removals need a record.
CREATE OR REPLACE TRIGGER attendance_hist_trg
AFTER DELETE ON attendance FOR EACH ROW
BEGIN
  hist_pkg.record('ATTENDANCE', :old.session_id || '/' || :old.resident_id, 'DELETE',
                  'scanned_at: ' || TO_CHAR(:old.scanned_at, 'YYYY-MM-DD HH24:MI') || ' by user ' || :old.scanned_by);
END;
/
