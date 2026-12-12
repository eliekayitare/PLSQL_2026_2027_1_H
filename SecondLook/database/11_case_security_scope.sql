-- Internal scope for definer-rights case reads. Grant no access to this view.
CREATE OR REPLACE VIEW sl_v_session_cases AS
SELECT c.case_id, c.status, c.opened_at, c.response_deadline, c.closed_at
FROM sl_cases c
WHERE EXISTS (
    SELECT 1
    FROM sl_users u
    JOIN sl_roles r ON r.role_id = u.role_id
    WHERE u.oracle_username = SYS_CONTEXT('USERENV', 'SESSION_USER')
      AND u.is_active = 'Y'
      AND (
          r.role_code = 'SUPERVISOR'
          OR (r.role_code = 'OWNER' AND c.owner_user_id = u.user_id)
          OR (r.role_code IN ('INSPECTOR', 'REVIEWER') AND EXISTS (
              SELECT 1 FROM sl_assignments a
              WHERE a.case_id = c.case_id AND a.assigned_user_id = u.user_id
                AND a.assignment_type = r.role_code
                AND (a.ended_at IS NULL OR
                     (c.status IN ('RESOLVED', 'WITHDRAWN') AND a.ended_at = c.closed_at))
          ))
      )
)
WITH READ ONLY;
