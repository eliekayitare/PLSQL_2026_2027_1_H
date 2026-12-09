

DELETE FROM role_permissions;
DELETE FROM app_users;
DELETE FROM roles;
DELETE FROM violations WHERE violation_code = 'NO_LICENSE';


INSERT INTO roles (role_name, description) VALUES ('ADMIN',   'Manages users, runs data loads, reads audit log');
INSERT INTO roles (role_name, description) VALUES ('OFFICER', 'Logs accidents, registers vehicles, issues tickets');
INSERT INTO roles (role_name, description) VALUES ('ANALYST', 'Reads reports and predictions, asks the data');

INSERT INTO role_permissions (role_id, action_code)
SELECT r.role_id, a.action_code
FROM roles r
JOIN (
  SELECT 'ADMIN' role_name, 'MANAGE_USERS'           action_code FROM dual UNION ALL
  SELECT 'ADMIN',           'RUN_LOAD'                           FROM dual UNION ALL
  SELECT 'ADMIN',           'VIEW_AUDIT'                         FROM dual UNION ALL
  SELECT 'ADMIN',           'VIEW_REPORTS'                       FROM dual UNION ALL
  SELECT 'OFFICER',         'LOG_ACCIDENT'                       FROM dual UNION ALL
  SELECT 'OFFICER',         'ADD_VEHICLE'                        FROM dual UNION ALL
  SELECT 'OFFICER',         'ISSUE_TICKET'                       FROM dual UNION ALL
  SELECT 'OFFICER',         'PAY_TICKET'                         FROM dual UNION ALL
  SELECT 'OFFICER',         'CANCEL_TICKET'                      FROM dual UNION ALL
  SELECT 'OFFICER',         'UPDATE_ACCIDENT_STATUS'             FROM dual UNION ALL
  SELECT 'ANALYST',         'VIEW_REPORTS'                       FROM dual UNION ALL
  SELECT 'ANALYST',         'VIEW_PREDICTIONS'                   FROM dual UNION ALL
  SELECT 'ANALYST',         'ASK_AI'                             FROM dual
) a ON a.role_name = r.role_name;


INSERT INTO app_users (username, full_name, role_id)
SELECT 'admin_alice',   'Alice Uwimana',      role_id FROM roles WHERE role_name = 'ADMIN';
INSERT INTO app_users (username, full_name, role_id)
SELECT 'officer_jean',  'Jean Habimana',      role_id FROM roles WHERE role_name = 'OFFICER';
INSERT INTO app_users (username, full_name, role_id)
SELECT 'officer_grace', 'Grace Mukamana',     role_id FROM roles WHERE role_name = 'OFFICER';
INSERT INTO app_users (username, full_name, role_id)
SELECT 'analyst_eric',  'Eric Niyonzima',     role_id FROM roles WHERE role_name = 'ANALYST';


INSERT INTO violations (violation_code, description, default_fine, is_critical)
VALUES ('NO_LICENSE', 'Driving without a valid licence or under age', 50000, 'Y');

COMMIT;


SELECT u.user_id, u.username, u.full_name, r.role_name, u.is_active
FROM app_users u JOIN roles r ON r.role_id = u.role_id
ORDER BY u.user_id;

SELECT r.role_name, COUNT(*) AS permissions
FROM role_permissions p JOIN roles r ON r.role_id = p.role_id
GROUP BY r.role_name ORDER BY r.role_name;