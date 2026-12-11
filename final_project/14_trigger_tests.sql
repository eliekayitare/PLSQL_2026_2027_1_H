SET SERVEROUTPUT ON

-- T1. Submit a new request as the Streets officer. NOTE THE ID IT PRINTS.
BEGIN pkg_officer.submit_request(pkg_access.user_id_of('officer_streets'),
  'Rubbish/Recyclable Material Collection','Streets Department','200 Demo St','19130','Trigger test'); END;
/
DEFINE new_id = 90000001
-- T2. HISTORY: the new request is logged as Open (trg_req_status_history, trg_req_audit)
SELECT h.history_id, h.request_id, o.status_name old_status, n.status_name new_status,
       u.username changed_by, h.changed_at
FROM status_history h
LEFT JOIN request_statuses o ON o.status_id = h.old_status_id
JOIN request_statuses n ON n.status_id = h.new_status_id
LEFT JOIN users u ON u.user_id = h.changed_by
WHERE h.request_id = &new_id ORDER BY h.history_id;

-- T3. Close it (an officer action)
BEGIN pkg_officer.close_request(pkg_access.user_id_of('officer_streets'), &new_id, 'Collected and cleared'); END;
/

-- T4. AUTOMATIC: resolution hours calculated and update time stamped
SELECT request_id, requested_at, closed_at, resolution_hours, updated_at
FROM service_requests WHERE request_id = &new_id;

-- T5. HISTORY: Open -> Closed, with who, and the audit log
SELECT h.history_id, o.status_name old_status, n.status_name new_status, u.username changed_by, h.changed_at
FROM status_history h
LEFT JOIN request_statuses o ON o.status_id = h.old_status_id
JOIN request_statuses n ON n.status_id = h.new_status_id
LEFT JOIN users u ON u.user_id = h.changed_by
WHERE h.request_id = &new_id ORDER BY h.history_id;

SELECT a.audit_id, u.username, a.action, a.record_id, a.old_value, a.new_value, a.changed_at
FROM audit_log a LEFT JOIN users u ON u.user_id = a.app_user_id
ORDER BY a.audit_id DESC FETCH FIRST 6 ROWS ONLY;

-- T6. BLOCKED: closed requests are locked (rule R9). Run each alone.
UPDATE service_requests SET status_notes = 'Editing a closed request' WHERE request_id = &new_id;
/
DELETE FROM service_requests WHERE request_id = &new_id;
/
-- T7. BLOCKED: closing date before the request date (rule R3)
UPDATE service_requests SET closed_at = requested_at - 1
WHERE request_id = (SELECT MIN(request_id) FROM service_requests
                    WHERE status_id = (SELECT status_id FROM request_statuses WHERE status_name = 'Open'));
/
-- T8. AUTOMATIC: late alert on an old open request (rule R6)
UPDATE service_requests SET status_notes = 'Follow-up by officer'
WHERE request_id = (SELECT MIN(request_id) FROM service_requests
                    WHERE status_id = (SELECT status_id FROM request_statuses WHERE status_name = 'Open'));
COMMIT;
SELECT alert_id, request_id, alert_type, message, created_at FROM alerts ORDER BY alert_id DESC FETCH FIRST 3 ROWS ONLY;

-- T9. ADMIN: only an admin may reopen (officer is refused, admin succeeds)
BEGIN pkg_admin.reopen_request(pkg_access.user_id_of('officer_streets'), &new_id, 'Reopened after complaint'); END;
/
BEGIN pkg_admin.reopen_request(pkg_access.user_id_of('admin1'), &new_id, 'Reopened after complaint'); END;
/
-- T10. ADMIN: deactivate a user, show they are blocked, reactivate, then see the audit
BEGIN pkg_admin.set_user_active(pkg_access.user_id_of('admin1'), 'officer_police', 'N'); END;
/
BEGIN pkg_officer.submit_request(pkg_access.user_id_of('officer_police'),
  'Rubbish/Recyclable Material Collection','Police Department','300 Demo St','19130','Test'); END;
/
BEGIN pkg_admin.set_user_active(pkg_access.user_id_of('admin1'), 'officer_police', 'Y'); END;
/
SELECT a.audit_id, u.username, a.action, a.table_name, a.record_id, a.old_value, a.new_value
FROM audit_log a LEFT JOIN users u ON u.user_id = a.app_user_id
ORDER BY a.audit_id DESC FETCH FIRST 8 ROWS ONLY;