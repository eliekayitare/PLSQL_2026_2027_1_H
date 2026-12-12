-- portal: what a person sees about themselves. Every function takes the acting
-- account and returns only that person's own records.

CREATE OR REPLACE PACKAGE portal_pkg AS
  -- Token of the caller's current, unexpired QR code (what their QR image encodes).
  FUNCTION my_qr(p_actor_id NUMBER) RETURN VARCHAR2;

  -- Every closed session in the caller's village since they registered:
  -- session_date, status, attended (Y/N), scanned_at.
  FUNCTION my_attendance(p_actor_id NUMBER) RETURN SYS_REFCURSOR;

  -- Sessions planned or open in the caller's village from today on.
  FUNCTION my_upcoming_sessions(p_actor_id NUMBER) RETURN SYS_REFCURSOR;
END portal_pkg;
/

CREATE OR REPLACE PACKAGE BODY portal_pkg AS
  FUNCTION me(p_actor_id NUMBER, p_action VARCHAR2) RETURN resident%ROWTYPE IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'RESIDENT,VILLAGE_LEADER', p_action);
    r       resident%ROWTYPE;
  BEGIN
    SELECT * INTO r FROM resident WHERE user_id = v_actor.user_id;
    RETURN r;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      err_pkg.raise_error(err_pkg.c_bad_input,
        'Account ' || v_actor.username || ' is not linked to a resident record.');
  END;

  FUNCTION my_qr(p_actor_id NUMBER) RETURN VARCHAR2 IS
    r       resident%ROWTYPE := me(p_actor_id, 'VIEW_OWN_QR');
    v_token qr_code.token%TYPE;
  BEGIN
    SELECT token INTO v_token FROM qr_code
     WHERE resident_id = r.resident_id AND status = 'ACTIVE' AND expires_on > clock_pkg.today;
    RETURN v_token;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      err_pkg.raise_error(err_pkg.c_qr_expired,
        'You have no valid QR code; ask your village leader to issue a new one.');
  END;

  FUNCTION my_attendance(p_actor_id NUMBER) RETURN SYS_REFCURSOR IS
    r   resident%ROWTYPE := me(p_actor_id, 'VIEW_OWN_ATTENDANCE');
    cur SYS_REFCURSOR;
  BEGIN
    OPEN cur FOR
      SELECT s.session_id, s.session_date, s.status,
             CASE WHEN a.resident_id IS NULL THEN 'N' ELSE 'Y' END AS attended,
             a.scanned_at
        FROM umuganda_session s
        LEFT JOIN attendance a ON a.session_id = s.session_id AND a.resident_id = r.resident_id
       WHERE s.village_id = r.village_id
         AND s.status = 'CLOSED'
         AND s.session_date >= r.registered_on
       ORDER BY s.session_date DESC;
    RETURN cur;
  END;

  FUNCTION my_upcoming_sessions(p_actor_id NUMBER) RETURN SYS_REFCURSOR IS
    r   resident%ROWTYPE := me(p_actor_id, 'VIEW_OWN_SESSIONS');
    cur SYS_REFCURSOR;
  BEGIN
    OPEN cur FOR
      SELECT s.session_id, s.session_date, s.status
        FROM umuganda_session s
       WHERE s.village_id = r.village_id
         AND s.status IN ('PLANNED', 'OPEN')
         AND s.session_date >= clock_pkg.today
       ORDER BY s.session_date;
    RETURN cur;
  END;
END portal_pkg;
/
