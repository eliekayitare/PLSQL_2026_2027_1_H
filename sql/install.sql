-- Installs every module in dependency order, as UMUGANDA:
--   sqlplus umuganda/<pw>@//localhost/FREEPDB1 @install.sql <admin-username>
-- Modules only reach each other through package APIs, in this direction:
--   core <- geo <- identity <- sessions <- reports <- automation, history
--        <- portal, analytics <- forecast <- invariants <- console, generator
WHENEVER SQLERROR EXIT FAILURE
WHENEVER OSERROR EXIT FAILURE
SET ECHO OFF FEEDBACK OFF VERIFY OFF SERVEROUTPUT ON

PROMPT core
@@core/tables.sql
@@core/core_pkg.sql
PROMPT geo
@@geo/tables.sql
@@geo/staging.sql
PROMPT identity
@@identity/tables.sql
@@identity/sec_pkg.sql
@@identity/identity_pkg.sql
PROMPT sessions
@@sessions/tables.sql
@@sessions/session_pkg.sql
PROMPT reports
@@reports/tables.sql
@@reports/report_pkg.sql
PROMPT automation
@@automation/automation.sql
PROMPT history
@@history/history.sql
PROMPT portal
@@portal/portal_pkg.sql
PROMPT analytics
@@analytics/views.sql
PROMPT forecast
@@forecast/forecast_pkg.sql
PROMPT invariants
@@invariants/invariants.sql
PROMPT ai grants
@@ai_grants.sql
PROMPT console
@@console/app_pkg.sql
PROMPT generator
@@generator/gen_pkg.sql

-- Stop here if anything failed to compile.
DECLARE
  v_bad VARCHAR2(4000);
BEGIN
  SELECT LISTAGG(object_type || ' ' || object_name, ', ') INTO v_bad
    FROM user_objects WHERE status = 'INVALID';
  IF v_bad IS NOT NULL THEN
    raise_application_error(-20000, 'Invalid objects: ' || v_bad);
  END IF;
END;
/

-- The first administrator cannot be created through the API (it needs an admin).
INSERT INTO app_user (username, full_name, role) VALUES ('&1', 'System Administrator', 'ADMIN');
COMMIT;
PROMPT installed
EXIT
