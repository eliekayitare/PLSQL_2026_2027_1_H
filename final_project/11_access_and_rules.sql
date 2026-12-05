
CREATE OR REPLACE PACKAGE pkg_rules AS
  c_min_note_length CONSTANT PLS_INTEGER := 5;   -- rule R10
END pkg_rules;
/
CREATE OR REPLACE PACKAGE pkg_access AS
  FUNCTION  user_id_of(p_username IN VARCHAR2) RETURN NUMBER;
  PROCEDURE check_access(p_user_id IN NUMBER, p_action IN VARCHAR2);
  FUNCTION  get_role   RETURN VARCHAR2;
  FUNCTION  get_agency RETURN NUMBER;
END pkg_access;
/
CREATE OR REPLACE PACKAGE BODY pkg_access AS
  g_role   VARCHAR2(30);
  g_agency NUMBER;

  FUNCTION can_do(p_role IN VARCHAR2, p_action IN VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    IF p_action IN ('SUBMIT_REQUEST','CLOSE_REQUEST') THEN
      RETURN p_role = 'AGENCY_OFFICER' OR p_role = 'ADMIN';
    ELSIF p_action = 'VIEW_REPORTS' THEN
      RETURN p_role = 'ANALYST' OR p_role = 'ADMIN' OR p_role = 'AGENCY_OFFICER';
    ELSIF p_action IN ('REOPEN_REQUEST','MANAGE_USERS','RUN_LOAD') THEN
      RETURN p_role = 'ADMIN';
    END IF;
    RETURN FALSE;
  END can_do;

  FUNCTION user_id_of(p_username IN VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT user_id INTO v FROM users WHERE username = p_username;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20003, 'User "' || p_username || '" does not exist.');
  END user_id_of;

  PROCEDURE check_access(p_user_id IN NUMBER, p_action IN VARCHAR2) IS
    v_role VARCHAR2(30); v_active CHAR(1); v_agency NUMBER;
  BEGIN
    BEGIN
      SELECT r.role_name, u.is_active, u.agency_id INTO v_role, v_active, v_agency
      FROM users u JOIN roles r ON r.role_id = u.role_id
      WHERE u.user_id = p_user_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20003, 'User ' || p_user_id || ' does not exist.');
    END;
    IF v_active = 'N' THEN
      RAISE_APPLICATION_ERROR(-20001, 'Your account is inactive. Contact the administrator (rule R7).');
    END IF;
    IF NOT can_do(v_role, p_action) THEN
      RAISE_APPLICATION_ERROR(-20002, 'Role ' || v_role || ' cannot perform ' || p_action || ' (rule R8).');
    END IF;
    g_role := v_role;
    g_agency := v_agency;
  END check_access;

  FUNCTION get_role   RETURN VARCHAR2 IS BEGIN RETURN g_role;   END;
  FUNCTION get_agency RETURN NUMBER   IS BEGIN RETURN g_agency; END;
END pkg_access;
/
CREATE OR REPLACE PACKAGE pkg_officer AS
  PROCEDURE submit_request(p_user_id IN NUMBER, p_service_name IN VARCHAR2,
                           p_agency_name IN VARCHAR2, p_address IN VARCHAR2,
                           p_zip IN VARCHAR2, p_notes IN VARCHAR2);
  PROCEDURE close_request(p_user_id IN NUMBER, p_request_id IN NUMBER, p_note IN VARCHAR2);
END pkg_officer;
/
CREATE OR REPLACE PACKAGE BODY pkg_officer AS
  PROCEDURE submit_request(p_user_id IN NUMBER, p_service_name IN VARCHAR2,
                           p_agency_name IN VARCHAR2, p_address IN VARCHAR2,
                           p_zip IN VARCHAR2, p_notes IN VARCHAR2) IS
    v_type NUMBER; v_agency NUMBER; v_area NUMBER; v_open NUMBER; v_id NUMBER;
  BEGIN
    pkg_access.check_access(p_user_id, 'SUBMIT_REQUEST');
    BEGIN
      SELECT service_type_id INTO v_type FROM service_types WHERE service_name = p_service_name;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20011, 'Service type "' || p_service_name || '" does not exist (rule R2).');
    END;
    BEGIN
      SELECT agency_id INTO v_agency FROM agencies WHERE agency_name = p_agency_name;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20011, 'Agency "' || p_agency_name || '" does not exist (rule R2).');
    END;
    IF pkg_access.get_role = 'AGENCY_OFFICER' AND v_agency <> NVL(pkg_access.get_agency, -1) THEN
      RAISE_APPLICATION_ERROR(-20013, 'You can only work on requests of your own agency (rule R4).');
    END IF;
    BEGIN
      SELECT area_id INTO v_area FROM areas WHERE zipcode = p_zip;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      v_area := NULL;
    END;
    SELECT status_id INTO v_open FROM request_statuses WHERE status_name = 'Open';
    INSERT INTO service_requests (service_type_id, agency_id, status_id, area_id,
                                  status_notes, address, requested_at, created_by)
    VALUES (v_type, v_agency, v_open, v_area, p_notes, p_address,
            SYS_EXTRACT_UTC(SYSTIMESTAMP), p_user_id)
    RETURNING request_id INTO v_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Request saved (id ' || v_id || '). Status: Open.');
  END submit_request;

  PROCEDURE close_request(p_user_id IN NUMBER, p_request_id IN NUMBER, p_note IN VARCHAR2) IS
    v_agency NUMBER; v_status VARCHAR2(20); v_closed NUMBER;
  BEGIN
    pkg_access.check_access(p_user_id, 'CLOSE_REQUEST');
    BEGIN
      SELECT r.agency_id, s.status_name INTO v_agency, v_status
      FROM service_requests r JOIN request_statuses s ON s.status_id = r.status_id
      WHERE r.request_id = p_request_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20011, 'Request ' || p_request_id || ' does not exist.');
    END;
    IF pkg_access.get_role = 'AGENCY_OFFICER' AND v_agency <> NVL(pkg_access.get_agency, -1) THEN
      RAISE_APPLICATION_ERROR(-20013, 'Request ' || p_request_id ||
        ' belongs to another agency. You can only work on your own agency (rule R4).');
    END IF;
    IF v_status = 'Closed' THEN
      RAISE_APPLICATION_ERROR(-20012, 'Request ' || p_request_id ||
        ' is already closed and locked (rule R9).');
    END IF;
    IF p_note IS NULL OR LENGTH(TRIM(p_note)) < pkg_rules.c_min_note_length THEN
      RAISE_APPLICATION_ERROR(-20014, 'A closing note of at least ' ||
        pkg_rules.c_min_note_length || ' characters is required (rule R10).');
    END IF;
    SELECT status_id INTO v_closed FROM request_statuses WHERE status_name = 'Closed';
    UPDATE service_requests
       SET status_id = v_closed,
           status_notes = SUBSTR(TRIM(p_note), 1, 1000),
           closed_at = SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE request_id = p_request_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Request ' || p_request_id || ' closed.');
  END close_request;
END pkg_officer;
/
CREATE OR REPLACE PACKAGE pkg_analyst AS
  PROCEDURE agency_summary(p_user_id IN NUMBER, p_top IN NUMBER DEFAULT 5);
END pkg_analyst;
/
CREATE OR REPLACE PACKAGE BODY pkg_analyst AS
  PROCEDURE agency_summary(p_user_id IN NUMBER, p_top IN NUMBER DEFAULT 5) IS
    CURSOR c_sum IS
      SELECT a.agency_name, COUNT(*) total,
             SUM(CASE WHEN s.status_name = 'Open' THEN 1 ELSE 0 END) open_requests
      FROM service_requests r
      JOIN agencies a ON a.agency_id = r.agency_id
      JOIN request_statuses s ON s.status_id = r.status_id
      GROUP BY a.agency_name
      ORDER BY total DESC
      FETCH FIRST p_top ROWS ONLY;
  BEGIN
    pkg_access.check_access(p_user_id, 'VIEW_REPORTS');
    DBMS_OUTPUT.PUT_LINE(RPAD('Agency', 45) || LPAD('Requests', 10) || LPAD('Open', 8));
    FOR r IN c_sum LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.agency_name, 45) || LPAD(r.total, 10) || LPAD(r.open_requests, 8));
    END LOOP;
  END agency_summary;
END pkg_analyst;
/



ALTER PACKAGE pkg_load COMPILE BODY;

SELECT object_name, object_type, status FROM user_objects
WHERE object_name = 'PKG_LOAD' ORDER BY 2;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name LIKE 'PKG_%'
ORDER BY object_name, object_type;