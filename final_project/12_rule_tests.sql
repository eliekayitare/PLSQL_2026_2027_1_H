
SET SERVEROUTPUT ON

SELECT u.user_id, u.username, r.role_name, u.is_active
FROM users u JOIN roles r ON r.role_id = u.role_id ORDER BY 1;

-- R7: inactive account must stop
BEGIN pkg_officer.submit_request(pkg_access.user_id_of('officer_inactive'), 'Rubbish/Recyclable Material Collection', 'Streets Department', '100 Demo St', '19130', 'Demo request'); END;
/
-- R8: analyst is read-only, cannot submit
BEGIN pkg_officer.submit_request(pkg_access.user_id_of('analyst1'), 'Rubbish/Recyclable Material Collection', 'Streets Department', '100 Demo St', '19130', 'Demo request'); END;
/
-- R4: a Police officer cannot work on a Streets request
BEGIN pkg_officer.submit_request(pkg_access.user_id_of('officer_police'), 'Rubbish/Recyclable Material Collection', 'Streets Department', '100 Demo St', '19130', 'Demo request'); END;
/
-- R2: invalid service type
BEGIN pkg_officer.submit_request(pkg_access.user_id_of('officer_streets'), 'Moon Landing', 'Streets Department', '100 Demo St', '19130', 'Demo request'); END;
/
-- Correct submission (note the id it prints)
BEGIN pkg_officer.submit_request(pkg_access.user_id_of('officer_streets'), 'Rubbish/Recyclable Material Collection', 'Streets Department', '100 Demo St', '19130', 'Demo request'); END;
/

-- R10: closing note too short
BEGIN pkg_officer.close_request(pkg_access.user_id_of('officer_streets'), 90000000, 'ok'); END;
/
-- R4: other agency's officer cannot close it
BEGIN pkg_officer.close_request(pkg_access.user_id_of('officer_police'), 90000000, 'Collected and cleared'); END;
/
-- R8: analyst cannot close
BEGIN pkg_officer.close_request(pkg_access.user_id_of('analyst1'), 90000000, 'Collected and cleared'); END;
/
-- Correct close
BEGIN pkg_officer.close_request(pkg_access.user_id_of('officer_streets'), 90000000, 'Collected and cleared'); END;
/
-- R9: already closed and locked
BEGIN pkg_officer.close_request(pkg_access.user_id_of('officer_streets'), 90000000, 'Collected and cleared'); END;
/
-- Analyst CAN read reports
BEGIN pkg_analyst.agency_summary(pkg_access.user_id_of('analyst1')); END;
/