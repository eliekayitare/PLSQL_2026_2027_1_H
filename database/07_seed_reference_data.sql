
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- Stop if the data is already there (run 01, 02, 03 again to start fresh)
DECLARE
  l_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_count FROM roles;
  IF l_count > 0 THEN
    RAISE_APPLICATION_ERROR(-20902,
      'Reference data already loaded. Run 01_tables.sql, 02 and 03 again to start fresh.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- Roles (fixed ids so the permission rows below are easy to read)
-- ---------------------------------------------------------------------
INSERT INTO roles (role_id, role_code, role_name, description) VALUES
  (1, 'ADMIN',   'Administrator',          'Manages users, roles, data loads and audit history');
INSERT INTO roles (role_id, role_code, role_name, description) VALUES
  (2, 'COACH',   'Coach',                  'Reviews team analytics and records evaluations for assigned teams');
INSERT INTO roles (role_id, role_code, role_name, description) VALUES
  (3, 'SCOUT',   'Scout',                  'Compares players and submits scouting reports');
INSERT INTO roles (role_id, role_code, role_name, description) VALUES
  (4, 'MANAGER', 'Team Manager / Analyst', 'Records match statistics, reviews reports, monitors forecasts');

-- ---------------------------------------------------------------------
-- Permissions: which role may do which action (checked by PKG_SECURITY)
-- ---------------------------------------------------------------------
INSERT INTO role_permissions (role_id, action_code)
  SELECT 1, column_value FROM TABLE(sys.odcivarchar2list(
    'MANAGE_USERS', 'VIEW_AUDIT', 'RUN_LOAD', 'RECORD_STATS', 'SAVE_PREDICTION',
    'VIEW_ANALYTICS', 'VIEW_PREDICTIONS'));
INSERT INTO role_permissions (role_id, action_code)
  SELECT 2, column_value FROM TABLE(sys.odcivarchar2list(
    'RECORD_STATS', 'RECORD_EVALUATION', 'VIEW_ANALYTICS', 'VIEW_PREDICTIONS'));
INSERT INTO role_permissions (role_id, action_code)
  SELECT 3, column_value FROM TABLE(sys.odcivarchar2list(
    'SUBMIT_REPORT', 'VIEW_ANALYTICS', 'VIEW_PREDICTIONS'));
INSERT INTO role_permissions (role_id, action_code)
  SELECT 4, column_value FROM TABLE(sys.odcivarchar2list(
    'RECORD_STATS', 'REVIEW_REPORT', 'SAVE_PREDICTION', 'VIEW_ANALYTICS', 'VIEW_PREDICTIONS'));

-- ---------------------------------------------------------------------
-- Competitions and seasons (match the CSV values Men/Women and 1314..1819)
-- ---------------------------------------------------------------------
INSERT INTO competitions (competition_id, gender_code, competition_name) VALUES (1, 'M', '1. Bundesliga Men');
INSERT INTO competitions (competition_id, gender_code, competition_name) VALUES (2, 'W', '1. Bundesliga Women');

INSERT INTO seasons (season_id, source_season, season_label, start_year) VALUES (1, 1314, '2013/14', 2013);
INSERT INTO seasons (season_id, source_season, season_label, start_year) VALUES (2, 1415, '2014/15', 2014);
INSERT INTO seasons (season_id, source_season, season_label, start_year) VALUES (3, 1516, '2015/16', 2015);
INSERT INTO seasons (season_id, source_season, season_label, start_year) VALUES (4, 1617, '2016/17', 2016);
INSERT INTO seasons (season_id, source_season, season_label, start_year) VALUES (5, 1718, '2017/18', 2017);
INSERT INTO seasons (season_id, source_season, season_label, start_year) VALUES (6, 1819, '2018/19', 2018);

-- ---------------------------------------------------------------------
-- Positions (the 6 names used in players.csv)
-- ---------------------------------------------------------------------
INSERT INTO positions (position_id, position_name) VALUES (1, 'Setter');
INSERT INTO positions (position_id, position_name) VALUES (2, 'Outside spiker');
INSERT INTO positions (position_id, position_name) VALUES (3, 'Middle block');
INSERT INTO positions (position_id, position_name) VALUES (4, 'Diagonal');
INSERT INTO positions (position_id, position_name) VALUES (5, 'Libero');
INSERT INTO positions (position_id, position_name) VALUES (6, 'Universal');

-- ---------------------------------------------------------------------
-- Demo users (fixed ids so demo commands like p_user_id => 3 never change)
-- ---------------------------------------------------------------------
INSERT INTO app_users (user_id, username, full_name, email, role_id, status) VALUES
  (1, 'admin_enock',   'Enock Kwihangana', 'admin@courtedge.test',   1, 'ACTIVE');
INSERT INTO app_users (user_id, username, full_name, email, role_id, status) VALUES
  (2, 'coach_jean',    'Jean Habimana',    'jean@courtedge.test',    2, 'ACTIVE');
INSERT INTO app_users (user_id, username, full_name, email, role_id, status) VALUES
  (3, 'coach_alice',   'Alice Uwase',      'alice@courtedge.test',   2, 'INACTIVE');   -- demo: inactive user is blocked
INSERT INTO app_users (user_id, username, full_name, email, role_id, status) VALUES
  (4, 'scout_eric',    'Eric Mugabo',      'eric@courtedge.test',    3, 'ACTIVE');
INSERT INTO app_users (user_id, username, full_name, email, role_id, status) VALUES
  (5, 'scout_grace',   'Grace Ingabire',   'grace@courtedge.test',   3, 'SUSPENDED');  -- demo: suspended user is blocked
INSERT INTO app_users (user_id, username, full_name, email, role_id, status) VALUES
  (6, 'manager_diane', 'Diane Mukamana',   'diane@courtedge.test',   4, 'ACTIVE');
INSERT INTO app_users (user_id, username, full_name, email, role_id, status) VALUES
  (7, 'analyst_paul',  'Paul Niyonzima',   'paul@courtedge.test',    4, 'ACTIVE');

COMMIT;

-- ---------------------------------------------------------------------
-- We inserted fixed ids, so move each identity counter past them.
-- Otherwise the next automatic id would be 1 and clash with the rows above.
-- ---------------------------------------------------------------------
ALTER TABLE roles        MODIFY role_id        GENERATED BY DEFAULT ON NULL AS IDENTITY (START WITH LIMIT VALUE);
ALTER TABLE competitions MODIFY competition_id GENERATED BY DEFAULT ON NULL AS IDENTITY (START WITH LIMIT VALUE);
ALTER TABLE seasons      MODIFY season_id      GENERATED BY DEFAULT ON NULL AS IDENTITY (START WITH LIMIT VALUE);
ALTER TABLE positions    MODIFY position_id    GENERATED BY DEFAULT ON NULL AS IDENTITY (START WITH LIMIT VALUE);
ALTER TABLE app_users    MODIFY user_id        GENERATED BY DEFAULT ON NULL AS IDENTITY (START WITH LIMIT VALUE);

-- ---------------------------------------------------------------------
-- Checks
-- ---------------------------------------------------------------------
-- Permission matrix: one row per role, the actions it may perform
SELECT r.role_code,
       LISTAGG(p.action_code, ', ') WITHIN GROUP (ORDER BY p.action_code) AS allowed_actions
FROM   roles r JOIN role_permissions p ON p.role_id = r.role_id
GROUP  BY r.role_id, r.role_code
ORDER  BY r.role_id;

-- Demo users with their role and status
SELECT u.user_id, u.username, r.role_code, u.status
FROM   app_users u JOIN roles r ON r.role_id = u.role_id
ORDER  BY u.user_id;

-- Counts: expect 4 roles, 7 users, 2 competitions, 6 seasons, 6 positions
SELECT (SELECT COUNT(*) FROM roles)        AS roles,
       (SELECT COUNT(*) FROM app_users)    AS users,
       (SELECT COUNT(*) FROM competitions) AS competitions,
       (SELECT COUNT(*) FROM seasons)      AS seasons,
       (SELECT COUNT(*) FROM positions)    AS positions
FROM dual;