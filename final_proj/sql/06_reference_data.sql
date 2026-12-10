

SET SERVEROUTPUT ON

-- Roles
INSERT INTO roles (role_name, description) VALUES
    ('ROAD_USER',       'Views expected traffic and jam hours, asks the AI');
INSERT INTO roles (role_name, description) VALUES
    ('TRAFFIC_OFFICER', 'Requests permits, logs and closes incidents, acknowledges alerts');
INSERT INTO roles (role_name, description) VALUES
    ('CITY_PLANNER',    'Requests and decides road-work permits, makes forecasts');
INSERT INTO roles (role_name, description) VALUES
    ('ADMIN',           'Manages users, loads data, makes forecasts, escalates alerts');

-- Permissions
INSERT INTO role_permissions (role_id, action_code)
SELECT r.role_id, a.action_code
FROM   roles r
       JOIN (
           SELECT 'ROAD_USER'       AS role_name, 'VIEW_TRAFFIC'      AS action_code FROM dual UNION ALL
           SELECT 'TRAFFIC_OFFICER',              'VIEW_TRAFFIC'                     FROM dual UNION ALL
           SELECT 'TRAFFIC_OFFICER',              'VIEW_OPERATIONS'                  FROM dual UNION ALL
           SELECT 'TRAFFIC_OFFICER',              'REQUEST_PERMIT'                   FROM dual UNION ALL
           SELECT 'TRAFFIC_OFFICER',              'LOG_INCIDENT'                     FROM dual UNION ALL
           SELECT 'TRAFFIC_OFFICER',              'CLOSE_INCIDENT'                   FROM dual UNION ALL
           SELECT 'TRAFFIC_OFFICER',              'ACKNOWLEDGE_ALERT'                FROM dual UNION ALL
           SELECT 'CITY_PLANNER',                 'VIEW_TRAFFIC'                     FROM dual UNION ALL
           SELECT 'CITY_PLANNER',                 'VIEW_OPERATIONS'                  FROM dual UNION ALL
           SELECT 'CITY_PLANNER',                 'REQUEST_PERMIT'                   FROM dual UNION ALL
           SELECT 'CITY_PLANNER',                 'APPROVE_PERMIT'                   FROM dual UNION ALL
           SELECT 'CITY_PLANNER',                 'REJECT_PERMIT'                    FROM dual UNION ALL
           SELECT 'CITY_PLANNER',                 'GENERATE_FORECAST'                FROM dual UNION ALL
           SELECT 'ADMIN',                        'VIEW_TRAFFIC'                     FROM dual UNION ALL
           SELECT 'ADMIN',                        'VIEW_OPERATIONS'                  FROM dual UNION ALL
           SELECT 'ADMIN',                        'GENERATE_FORECAST'                FROM dual UNION ALL
           SELECT 'ADMIN',                        'ESCALATE_ALERTS'                  FROM dual UNION ALL
           SELECT 'ADMIN',                        'LOAD_DATA'                        FROM dual UNION ALL
           SELECT 'ADMIN',                        'MANAGE_USERS'                     FROM dual
       ) a ON a.role_name = r.role_name;

-- Users
INSERT INTO app_users (username, full_name, email, role_id, status)
SELECT 'admin_grace', 'Grace Mukamana', 'grace@traffic.test', role_id, 'ACTIVE'
FROM roles WHERE role_name = 'ADMIN';

INSERT INTO app_users (username, full_name, email, role_id, status)
SELECT 'officer_jean', 'Jean Habimana', 'jean@traffic.test', role_id, 'ACTIVE'
FROM roles WHERE role_name = 'TRAFFIC_OFFICER';

INSERT INTO app_users (username, full_name, email, role_id, status)
SELECT 'officer_eric', 'Eric Niyonzima', 'eric@traffic.test', role_id, 'INACTIVE'
FROM roles WHERE role_name = 'TRAFFIC_OFFICER';

INSERT INTO app_users (username, full_name, email, role_id, status)
SELECT 'planner_diane', 'Diane Uwase', 'diane@traffic.test', role_id, 'ACTIVE'
FROM roles WHERE role_name = 'CITY_PLANNER';

INSERT INTO app_users (username, full_name, email, role_id, status)
SELECT 'planner_patrick', 'Patrick Mugisha', 'patrick@traffic.test', role_id, 'ACTIVE'
FROM roles WHERE role_name = 'CITY_PLANNER';

INSERT INTO app_users (username, full_name, email, role_id, status)
SELECT 'user_kevin', 'Kevin Ishimwe', 'kevin@traffic.test', role_id, 'ACTIVE'
FROM roles WHERE role_name = 'ROAD_USER';

-- Roads
INSERT INTO roads (road_name, direction, city) VALUES ('I-94',  'WB', 'Minneapolis - St Paul');
INSERT INTO roads (road_name, direction, city) VALUES ('I-94',  'EB', 'Minneapolis - St Paul');
INSERT INTO roads (road_name, direction, city) VALUES ('I-35W', 'NB', 'Minneapolis');

-- Locations
INSERT INTO locations (road_id, location_name)
SELECT road_id, 'Station 301 (midway point)'  FROM roads WHERE road_name = 'I-94'  AND direction = 'WB';
INSERT INTO locations (road_id, location_name)
SELECT road_id, 'West section, Minneapolis'    FROM roads WHERE road_name = 'I-94'  AND direction = 'WB';
INSERT INTO locations (road_id, location_name)
SELECT road_id, 'East section, St Paul'        FROM roads WHERE road_name = 'I-94'  AND direction = 'WB';
INSERT INTO locations (road_id, location_name)
SELECT road_id, 'Station 301 eastbound'        FROM roads WHERE road_name = 'I-94'  AND direction = 'EB';
INSERT INTO locations (road_id, location_name)
SELECT road_id, 'Downtown section'             FROM roads WHERE road_name = 'I-35W' AND direction = 'NB';

COMMIT;

SELECT (SELECT COUNT(*) FROM roles)            AS roles,
       (SELECT COUNT(*) FROM role_permissions) AS permissions,
       (SELECT COUNT(*) FROM app_users)        AS users,
       (SELECT COUNT(*) FROM roads)            AS roads,
       (SELECT COUNT(*) FROM locations)        AS locations
FROM   dual;
