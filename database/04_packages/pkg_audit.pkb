-- =====================================================================
-- CourtEdge - PKG_AUDIT body
-- Run as COURTEDGE (F5), after pkg_security.pkb.
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_audit AS

  PROCEDURE log_action(p_action    IN VARCHAR2,
                       p_table     IN VARCHAR2,
                       p_record_id IN NUMBER   DEFAULT NULL,
                       p_old_value IN VARCHAR2 DEFAULT NULL,
                       p_new_value IN VARCHAR2 DEFAULT NULL,
                       p_status    IN VARCHAR2 DEFAULT 'SUCCESS') IS
  BEGIN
    INSERT INTO audit_log (app_user, action, table_name, record_id, old_value, new_value, status)
    VALUES (pkg_security.current_user_name, UPPER(p_action), UPPER(p_table), p_record_id,
            SUBSTR(p_old_value, 1, 4000), SUBSTR(p_new_value, 1, 4000), p_status);
  END log_action;

  PROCEDURE log_denied(p_user_id IN NUMBER,
                       p_action  IN VARCHAR2,
                       p_reason  IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;   -- kept even when the caller's work is rolled back
    l_username app_users.username%TYPE;
  BEGIN
    SELECT MAX(username) INTO l_username FROM app_users WHERE user_id = p_user_id;

    INSERT INTO audit_log (app_user, action, table_name, record_id, new_value, status)
    VALUES (NVL(l_username, 'user_id ' || p_user_id), 'ACCESS_DENIED', 'SECURITY', p_user_id,
            'Tried ' || UPPER(p_action) || ': ' || p_reason, 'DENIED');
    COMMIT;                          -- commits only this autonomous insert
  END log_denied;

  PROCEDURE show_history(p_user_id IN NUMBER,
                         p_table   IN VARCHAR2 DEFAULT NULL,
                         p_rows    IN PLS_INTEGER DEFAULT 15) IS
    CURSOR c_history(cp_table VARCHAR2, cp_rows PLS_INTEGER) IS
      SELECT changed_at, app_user, action, table_name, record_id, old_value, new_value, status
      FROM   audit_log
      WHERE  cp_table IS NULL OR table_name = UPPER(cp_table)
      ORDER  BY audit_id DESC
      FETCH FIRST cp_rows ROWS ONLY;
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_AUDIT');

    DBMS_OUTPUT.PUT_LINE('=== CourtEdge history ' ||
                         CASE WHEN p_table IS NOT NULL THEN '(' || UPPER(p_table) || ') ' END ||
                         '- latest ' || p_rows || ' ===');
    DBMS_OUTPUT.PUT_LINE(RPAD('WHEN', 16) || RPAD('USER', 15) || RPAD('ACTION', 15) ||
                         RPAD('TABLE', 20) || RPAD('ID', 7) || RPAD('STATUS', 8) || 'DETAIL');
    FOR r IN c_history(p_table, p_rows) LOOP
      DBMS_OUTPUT.PUT_LINE(
        RPAD(TO_CHAR(r.changed_at, 'DD-MON HH24:MI:SS'), 16) ||
        RPAD(NVL(r.app_user, '-'), 15) ||
        RPAD(r.action, 15) ||
        RPAD(r.table_name, 20) ||
        RPAD(NVL(TO_CHAR(r.record_id), '-'), 7) ||
        RPAD(r.status, 8) ||
        SUBSTR(CASE WHEN r.old_value IS NOT NULL THEN r.old_value || ' -> ' END || r.new_value, 1, 90));
    END LOOP;
  END show_history;

END pkg_audit;
/
