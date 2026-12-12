-- core: error codes, the clock and the audit trail every module uses.

CREATE OR REPLACE PACKAGE err_pkg AS
  -- Accounts and roles
  c_unknown_user      CONSTANT PLS_INTEGER := -20001;
  c_inactive_user     CONSTANT PLS_INTEGER := -20002;
  c_role_denied       CONSTANT PLS_INTEGER := -20003;
  c_out_of_scope      CONSTANT PLS_INTEGER := -20004;
  -- QR scanning
  c_qr_invalid        CONSTANT PLS_INTEGER := -20010;
  c_qr_expired        CONSTANT PLS_INTEGER := -20011;
  c_qr_revoked        CONSTANT PLS_INTEGER := -20012;
  c_resident_inactive CONSTANT PLS_INTEGER := -20013;
  c_wrong_village     CONSTANT PLS_INTEGER := -20014;
  c_already_scanned   CONSTANT PLS_INTEGER := -20015;
  -- Sessions
  c_session_missing   CONSTANT PLS_INTEGER := -20020;
  c_session_not_open  CONSTANT PLS_INTEGER := -20021;
  c_wrong_date        CONSTANT PLS_INTEGER := -20022;
  c_session_exists    CONSTANT PLS_INTEGER := -20023;
  -- Materials
  c_over_allocation   CONSTANT PLS_INTEGER := -20030;
  -- Reports
  c_report_incomplete CONSTANT PLS_INTEGER := -20040;
  c_report_locked     CONSTANT PLS_INTEGER := -20041;
  c_report_state      CONSTANT PLS_INTEGER := -20042;
  -- Anything else the caller sent wrong
  c_bad_input         CONSTANT PLS_INTEGER := -20050;

  -- Named exceptions for the same codes, so callers can write
  --   EXCEPTION WHEN err_pkg.e_qr_expired THEN ...
  e_unknown_user      EXCEPTION; PRAGMA EXCEPTION_INIT(e_unknown_user,      -20001);
  e_inactive_user     EXCEPTION; PRAGMA EXCEPTION_INIT(e_inactive_user,     -20002);
  e_role_denied       EXCEPTION; PRAGMA EXCEPTION_INIT(e_role_denied,       -20003);
  e_out_of_scope      EXCEPTION; PRAGMA EXCEPTION_INIT(e_out_of_scope,      -20004);
  e_qr_invalid        EXCEPTION; PRAGMA EXCEPTION_INIT(e_qr_invalid,        -20010);
  e_qr_expired        EXCEPTION; PRAGMA EXCEPTION_INIT(e_qr_expired,        -20011);
  e_qr_revoked        EXCEPTION; PRAGMA EXCEPTION_INIT(e_qr_revoked,        -20012);
  e_resident_inactive EXCEPTION; PRAGMA EXCEPTION_INIT(e_resident_inactive, -20013);
  e_wrong_village     EXCEPTION; PRAGMA EXCEPTION_INIT(e_wrong_village,     -20014);
  e_already_scanned   EXCEPTION; PRAGMA EXCEPTION_INIT(e_already_scanned,   -20015);
  e_session_missing   EXCEPTION; PRAGMA EXCEPTION_INIT(e_session_missing,   -20020);
  e_session_not_open  EXCEPTION; PRAGMA EXCEPTION_INIT(e_session_not_open,  -20021);
  e_wrong_date        EXCEPTION; PRAGMA EXCEPTION_INIT(e_wrong_date,        -20022);
  e_session_exists    EXCEPTION; PRAGMA EXCEPTION_INIT(e_session_exists,    -20023);
  e_over_allocation   EXCEPTION; PRAGMA EXCEPTION_INIT(e_over_allocation,   -20030);
  e_report_incomplete EXCEPTION; PRAGMA EXCEPTION_INIT(e_report_incomplete, -20040);
  e_report_locked     EXCEPTION; PRAGMA EXCEPTION_INIT(e_report_locked,     -20041);
  e_report_state      EXCEPTION; PRAGMA EXCEPTION_INIT(e_report_state,      -20042);
  e_bad_input         EXCEPTION; PRAGMA EXCEPTION_INIT(e_bad_input,         -20050);

  PROCEDURE raise_error(p_code PLS_INTEGER, p_message VARCHAR2);

  -- Short label for a code, e.g. -20011 -> 'QR code expired'.
  FUNCTION label(p_code PLS_INTEGER) RETURN VARCHAR2;

  -- True for this system's own rule errors (-20001 .. -20099).
  FUNCTION is_rule_error(p_code PLS_INTEGER) RETURN BOOLEAN;
END err_pkg;
/

CREATE OR REPLACE PACKAGE BODY err_pkg AS
  PROCEDURE raise_error(p_code PLS_INTEGER, p_message VARCHAR2) IS
  BEGIN
    raise_application_error(p_code, p_message);
  END;

  FUNCTION label(p_code PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
      WHEN -20001 THEN 'Unknown account'       WHEN -20002 THEN 'Account inactive'
      WHEN -20003 THEN 'Not allowed for your role' WHEN -20004 THEN 'Outside your area'
      WHEN -20010 THEN 'QR code not recognised' WHEN -20011 THEN 'QR code expired'
      WHEN -20012 THEN 'QR code revoked'       WHEN -20013 THEN 'Resident inactive'
      WHEN -20014 THEN 'Resident of another village' WHEN -20015 THEN 'Already scanned'
      WHEN -20020 THEN 'No such session'       WHEN -20021 THEN 'Session not open'
      WHEN -20022 THEN 'Wrong date'            WHEN -20023 THEN 'Session already exists'
      WHEN -20030 THEN 'More used than allocated'
      WHEN -20040 THEN 'Report incomplete'     WHEN -20041 THEN 'Report locked'
      WHEN -20042 THEN 'Report in the wrong state' WHEN -20050 THEN 'Invalid input'
      ELSE 'Error' END;
  END;

  FUNCTION is_rule_error(p_code PLS_INTEGER) RETURN BOOLEAN IS
  BEGIN
    RETURN p_code BETWEEN -20099 AND -20001;
  END;
END err_pkg;
/

-- All "now" and "today" questions go through here, in Kigali time, so that
-- tests and the history generator can stand on a chosen date.
CREATE OR REPLACE PACKAGE clock_pkg AS
  FUNCTION now RETURN TIMESTAMP WITH TIME ZONE;
  FUNCTION today RETURN DATE;
  PROCEDURE set_fixed(p_at TIMESTAMP WITH TIME ZONE);
  PROCEDURE reset;
END clock_pkg;
/

CREATE OR REPLACE PACKAGE BODY clock_pkg AS
  g_fixed TIMESTAMP WITH TIME ZONE;

  FUNCTION now RETURN TIMESTAMP WITH TIME ZONE IS
  BEGIN
    RETURN NVL(g_fixed, SYSTIMESTAMP AT TIME ZONE 'Africa/Kigali');
  END;

  FUNCTION today RETURN DATE IS
  BEGIN
    RETURN TRUNC(CAST(now AT TIME ZONE 'Africa/Kigali' AS DATE));
  END;

  PROCEDURE set_fixed(p_at TIMESTAMP WITH TIME ZONE) IS
    v_allowed app_setting.value%TYPE;
  BEGIN
    SELECT value INTO v_allowed FROM app_setting WHERE name = 'ALLOW_CLOCK_OVERRIDE';
    IF v_allowed <> 'Y' THEN
      err_pkg.raise_error(err_pkg.c_role_denied, 'The clock cannot be changed on this database.');
    END IF;
    g_fixed := p_at;
  END;

  PROCEDURE reset IS
  BEGIN
    g_fixed := NULL;
  END;
END clock_pkg;
/

CREATE OR REPLACE PACKAGE audit_pkg AS
  PROCEDURE ok(p_actor_id NUMBER, p_action VARCHAR2, p_key VARCHAR2, p_message VARCHAR2 DEFAULT NULL);
  -- Writes a DENIED row that survives the caller's rollback, then raises.
  PROCEDURE deny(p_actor_id NUMBER, p_action VARCHAR2, p_key VARCHAR2,
                 p_code PLS_INTEGER, p_message VARCHAR2);
END audit_pkg;
/

CREATE OR REPLACE PACKAGE BODY audit_pkg AS
  PROCEDURE log_denied(p_actor_id NUMBER, p_action VARCHAR2, p_key VARCHAR2, p_message VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    INSERT INTO audit_log (actor_id, action, entity_key, outcome, message)
    VALUES (p_actor_id, p_action, SUBSTR(p_key, 1, 100), 'DENIED', SUBSTR(p_message, 1, 400));
    COMMIT;
  END;

  PROCEDURE ok(p_actor_id NUMBER, p_action VARCHAR2, p_key VARCHAR2, p_message VARCHAR2 DEFAULT NULL) IS
  BEGIN
    INSERT INTO audit_log (actor_id, action, entity_key, outcome, message)
    VALUES (p_actor_id, p_action, SUBSTR(p_key, 1, 100), 'OK', SUBSTR(p_message, 1, 400));
  END;

  PROCEDURE deny(p_actor_id NUMBER, p_action VARCHAR2, p_key VARCHAR2,
                 p_code PLS_INTEGER, p_message VARCHAR2) IS
  BEGIN
    log_denied(p_actor_id, p_action, p_key, p_message);
    err_pkg.raise_error(p_code, p_message);
  END;
END audit_pkg;
/
