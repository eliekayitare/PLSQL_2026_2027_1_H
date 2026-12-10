-- =====================================================================
--  Pharma Predict - Stage 1: authentication + web read layer
--  File: sql/13_auth_and_web.sql
--
--  WHAT THIS FILE DOES
--   1. adds password columns to APP_USERS (idempotent, safe to re-run)
--   2. creates PKG_AUTH  - set passwords + login (hash, lockout, audit)
--   3. creates PKG_WEB   - one function per web page (SYS_REFCURSOR)
--   4. grants EXECUTE to the read-only web user PHARMA_WEB
--
--  RUN ORDER (important)
--   PART 0  -> run connected as SYSTEM (creates the web user)
--   PART 1+ -> run connected as PHARMA   (this is the main script)
--
--  NOTE: nothing here changes existing tables/views/packages except
--        adding the three new columns to APP_USERS. All business
--        rules and role checks live in PL/SQL, never in Python.
-- =====================================================================


-- =====================================================================
-- PART 0 - RUN AS SYSTEM  (copy these lines into a SYSTEM worksheet)
-- ---------------------------------------------------------------------
--  SQL Developer / SQL*Plus will prompt for &web_password; do not
--  write the real password in this file. Then put the same value in
--  web/.env as DB_PASSWORD (that file is git-ignored).
--
--   CREATE USER pharma_web IDENTIFIED BY "&web_password";
--   GRANT CREATE SESSION TO pharma_web;
--
--  Check it worked:
--   SELECT username, account_status FROM dba_users
--    WHERE username = 'PHARMA_WEB';        -- expect OPEN
-- =====================================================================


-- =====================================================================
-- PART 1 - RUN AS PHARMA
-- =====================================================================
ALTER SESSION SET CURRENT_SCHEMA = PHARMA;

-- ---------------------------------------------------------------------
-- 1. New password columns on APP_USERS.
--    Written as a block so re-running the script does not fail with
--    ORA-01430 (column already exists).
-- ---------------------------------------------------------------------
DECLARE
  PROCEDURE add_column (p_name VARCHAR2, p_type VARCHAR2) IS
    l_exists NUMBER;
  BEGIN
    SELECT COUNT(*) INTO l_exists
      FROM all_tab_columns
     WHERE owner       = SYS_CONTEXT('USERENV', 'CURRENT_SCHEMA')
       AND table_name  = 'APP_USERS'
       AND column_name = p_name;

    IF l_exists = 0 THEN
      EXECUTE IMMEDIATE 'ALTER TABLE app_users ADD (' || p_name || ' ' || p_type || ')';
      DBMS_OUTPUT.PUT_LINE('added column APP_USERS.' || p_name);
    ELSE
      DBMS_OUTPUT.PUT_LINE('column APP_USERS.' || p_name || ' already exists');
    END IF;
  END;
BEGIN
  add_column('PASSWORD_HASH', 'RAW(32)');
  add_column('PASSWORD_SALT', 'RAW(16)');
  add_column('FAILED_LOGINS', 'NUMBER DEFAULT 0');
END;
/


-- ---------------------------------------------------------------------
-- 2. PKG_AUTH - passwords and login
--    - set_password : ADMIN only, min 8 characters, salt + SHA256
--    - login        : returns the role name; same message for unknown
--                     user and wrong password; locks after 5 failures
--    - every success/failure is written to AUDIT_LOG
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_auth AS

  -- error codes used by this package
  e_invalid_login  EXCEPTION;  -- -20030
  e_account_locked EXCEPTION;  -- -20031
  e_short_password EXCEPTION;  -- -20032
  e_user_missing   EXCEPTION;  -- -20033

  PRAGMA EXCEPTION_INIT(e_invalid_login,  -20030);
  PRAGMA EXCEPTION_INIT(e_account_locked, -20031);
  PRAGMA EXCEPTION_INIT(e_short_password, -20032);
  PRAGMA EXCEPTION_INIT(e_user_missing,   -20033);

  -- ADMIN only: set (or reset) a user's password. Also clears the lock counter.
  PROCEDURE set_password(p_admin IN VARCHAR2,
                         p_username IN VARCHAR2,
                         p_password IN VARCHAR2);

  -- Public login. Returns the role name (ADMIN / ANALYST / PHARMACIST).
  FUNCTION login(p_username IN VARCHAR2,
                 p_password IN VARCHAR2) RETURN VARCHAR2;

END pkg_auth;
/

CREATE OR REPLACE PACKAGE BODY pkg_auth AS

  c_max_failures CONSTANT PLS_INTEGER := 5;

  -- Writes the audit row and saves the counter in its own transaction,
  -- so the information survives even when LOGIN then raises an error.
  -- p_action must be 'UPDATE' or 'DENIED' because the existing table
  -- AUDIT_LOG has a check constraint allowing only INSERT/UPDATE/DELETE/DENIED.
  PROCEDURE record_attempt(p_username IN VARCHAR2,
                           p_action   IN VARCHAR2,   -- 'UPDATE' or 'DENIED'
                           p_reason   IN VARCHAR2,
                           p_failures IN NUMBER,     -- new failed_logins value
                           p_lock     IN BOOLEAN) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    l_lock_flag CHAR(1);              -- 'N' only when the account must be locked
  BEGIN
    IF p_lock THEN
      l_lock_flag := 'N';
    END IF;

    IF p_failures IS NOT NULL THEN
      UPDATE app_users
         SET failed_logins = p_failures,
             is_active     = NVL(l_lock_flag, is_active)
       WHERE UPPER(username) = UPPER(TRIM(p_username));
    END IF;

    INSERT INTO audit_log (table_name, record_id, action, new_value, changed_by)
    VALUES ('APP_USERS',
            SUBSTR(UPPER(TRIM(p_username)), 1, 50),
            p_action,
            SUBSTR(p_reason, 1, 4000),
            SUBSTR(UPPER(TRIM(p_username)), 1, 50));

    COMMIT;
  END record_attempt;

  PROCEDURE set_password(p_admin IN VARCHAR2,
                         p_username IN VARCHAR2,
                         p_password IN VARCHAR2) IS
    l_salt RAW(16);
    l_hash RAW(32);
  BEGIN
    -- only an ADMIN may change passwords
    pkg_security.check_access(p_admin, 'ADMIN');

    IF p_password IS NULL OR LENGTH(p_password) < 8 THEN
      RAISE_APPLICATION_ERROR(-20032, 'Password must be at least 8 characters.');
    END IF;

    -- salt is random for every password: same password gives a different hash.
    -- STANDARD_HASH is a SQL function, so we call it with SELECT ... FROM dual.
    l_salt := SYS_GUID();
    SELECT STANDARD_HASH(l_salt || UTL_RAW.CAST_TO_RAW(p_password), 'SHA256')
      INTO l_hash
      FROM dual;

    UPDATE app_users
       SET password_hash = l_hash,
           password_salt = l_salt,
           failed_logins = 0
     WHERE UPPER(username) = UPPER(TRIM(p_username));

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20033, 'User not found: ' || p_username);
    END IF;

    -- action 'UPDATE' because AUDIT_LOG only accepts INSERT/UPDATE/DELETE/DENIED
    INSERT INTO audit_log (table_name, record_id, action, new_value, changed_by)
    VALUES ('APP_USERS', SUBSTR(p_username, 1, 50), 'UPDATE',
            'password changed by ' || p_admin, SUBSTR(p_admin, 1, 50));
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Password set for ' || LOWER(TRIM(p_username)) || '.');
  END set_password;

  FUNCTION login(p_username IN VARCHAR2,
                 p_password IN VARCHAR2) RETURN VARCHAR2 IS
    l_role     VARCHAR2(30);
    l_active   CHAR(1);
    l_hash     RAW(32);
    l_salt     RAW(16);
    l_check    RAW(32);
    l_failed   NUMBER;
    l_new_fail NUMBER;
  BEGIN
    -- an empty box on the login form arrives here as NULL: reject it cleanly
    IF p_username IS NULL OR p_password IS NULL THEN
      record_attempt('(blank)', 'DENIED', 'Login failed: missing username or password',
                     NULL, FALSE);
      RAISE_APPLICATION_ERROR(-20030, 'Invalid username or password.');
    END IF;

    BEGIN
      SELECT r.role_name, u.is_active, u.password_hash, u.password_salt,
             NVL(u.failed_logins, 0)
        INTO l_role, l_active, l_hash, l_salt, l_failed
        FROM app_users u
        JOIN roles r ON r.role_id = u.role_id
       WHERE UPPER(u.username) = UPPER(TRIM(p_username));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        -- same message as a wrong password: do not reveal which one it was
        record_attempt(p_username, 'DENIED', 'Login failed: unknown username', NULL, FALSE);
        RAISE_APPLICATION_ERROR(-20030, 'Invalid username or password.');
    END;

    IF l_active <> 'Y' THEN
      record_attempt(p_username, 'DENIED', 'Login failed: account inactive', NULL, FALSE);
      RAISE_APPLICATION_ERROR(-20002,
        'Access denied: account ''' || p_username || ''' is inactive.');
    END IF;

    -- no password set yet (or hash missing) -> counted as a failed login
    IF l_hash IS NULL OR l_salt IS NULL THEN
      l_new_fail := l_failed + 1;
      record_attempt(p_username, 'DENIED', 'Login failed: no password set',
                     l_new_fail, l_new_fail >= c_max_failures);
      IF l_new_fail >= c_max_failures THEN
        RAISE_APPLICATION_ERROR(-20031,
          'Account locked after ' || c_max_failures || ' failed login attempts.');
      END IF;
      RAISE_APPLICATION_ERROR(-20030, 'Invalid username or password.');
    END IF;

    -- recompute the hash with the stored salt and compare
    SELECT STANDARD_HASH(l_salt || UTL_RAW.CAST_TO_RAW(p_password), 'SHA256')
      INTO l_check
      FROM dual;

    IF l_check <> l_hash THEN
      l_new_fail := l_failed + 1;

      IF l_new_fail >= c_max_failures THEN
        -- 5th failure: lock the account and say so
        record_attempt(p_username, 'UPDATE',
                       'Account locked after ' || c_max_failures || ' failed attempts',
                       l_new_fail, TRUE);
        RAISE_APPLICATION_ERROR(-20031,
          'Account locked after ' || c_max_failures ||
          ' failed login attempts. Ask an administrator to unlock it.');
      END IF;

      record_attempt(p_username, 'DENIED',
                     'Wrong password (attempt ' || l_new_fail || ' of ' || c_max_failures || ')',
                     l_new_fail, FALSE);
      RAISE_APPLICATION_ERROR(-20030, 'Invalid username or password.');
    END IF;

    -- success: clear the counter and log it
    record_attempt(p_username, 'UPDATE', 'Login successful as ' || l_role, 0, FALSE);
    RETURN l_role;
  END login;

END pkg_auth;
/


-- ---------------------------------------------------------------------
-- 3. PKG_WEB - one function per page, each returns a SYS_REFCURSOR.
--    Every function starts with pkg_security.check_access, so the
--    database (not the website) decides who may read what.
--    Read dashboards: ADMIN, ANALYST, PHARMACIST
--    Data quality : ADMIN, ANALYST
--    Users / audit: ADMIN
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_web AS

  FUNCTION kpis(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION shipments(p_username IN VARCHAR2,
                     p_country  IN VARCHAR2 DEFAULT NULL,
                     p_status   IN VARCHAR2 DEFAULT NULL,
                     p_rows     IN NUMBER   DEFAULT 200) RETURN SYS_REFCURSOR;

  FUNCTION vendor_delays(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION freight_by_country(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION price_growth(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION price_vs_inflation(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION yearly_prices(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION forecast(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION forecast_compare(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION forecast_backtest(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION alerts(p_username IN VARCHAR2,
                  p_status   IN VARCHAR2 DEFAULT NULL) RETURN SYS_REFCURSOR;

  FUNCTION load_report(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION rejected_rows(p_username IN VARCHAR2,
                         p_rows     IN NUMBER DEFAULT 100) RETURN SYS_REFCURSOR;

  FUNCTION users(p_admin IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION audit_log(p_admin IN VARCHAR2,
                     p_rows  IN NUMBER DEFAULT 100) RETURN SYS_REFCURSOR;

  -- p_kind = COUNTRY / VENDOR / PRODUCT (drop-down lists)
  FUNCTION lookups(p_username IN VARCHAR2,
                   p_kind     IN VARCHAR2) RETURN SYS_REFCURSOR;

END pkg_web;
/

CREATE OR REPLACE PACKAGE BODY pkg_web AS

  -- -------------------------------------------------------------------
  -- Overview cards
  -- -------------------------------------------------------------------
  FUNCTION kpis(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT (SELECT COUNT(*) FROM shipments)                       AS total_shipments,
             (SELECT COUNT(*) FROM shipments
               WHERE status = 'DELAYED')                            AS delayed_shipments,
             (SELECT ROUND(COUNT(CASE WHEN status = 'DELAYED' THEN 1 END)
                           / COUNT(*) * 100, 2)
                FROM shipments)                                     AS delay_rate_pct,
             (SELECT COUNT(*) FROM alerts
               WHERE status = 'OPEN')                               AS open_alerts,
             (SELECT MAX(predicted_price) KEEP (DENSE_RANK LAST ORDER BY forecast_year)
                FROM price_forecasts
               WHERE group_code = 'HRDT' AND is_best = 'Y')         AS hrdt_price,
             (SELECT MAX(forecast_year)
                FROM price_forecasts
               WHERE group_code = 'HRDT' AND is_best = 'Y')         AS hrdt_year,
             (SELECT MAX(predicted_price) KEEP (DENSE_RANK LAST ORDER BY forecast_year)
                FROM price_forecasts
               WHERE group_code = 'ARV' AND is_best = 'Y')          AS arv_price,
             (SELECT MAX(forecast_year)
                FROM price_forecasts
               WHERE group_code = 'ARV' AND is_best = 'Y')          AS arv_year
        FROM dual;

    RETURN l_ref;
  END kpis;

  -- -------------------------------------------------------------------
  -- Shipments page with optional country / status filters
  -- -------------------------------------------------------------------
  FUNCTION shipments(p_username IN VARCHAR2,
                     p_country  IN VARCHAR2 DEFAULT NULL,
                     p_status   IN VARCHAR2 DEFAULT NULL,
                     p_rows     IN NUMBER   DEFAULT 200) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT shipment_id, country_name, vendor_name, item_description, group_code,
             shipment_mode, scheduled_date, delivered_date, status,
             quantity, unit_price, freight_cost_usd
        FROM v_shipment_details
       WHERE (p_country IS NULL OR country_name = p_country)
         AND (p_status  IS NULL OR status = UPPER(p_status))
       ORDER BY scheduled_date DESC
       FETCH FIRST NVL(p_rows, 200) ROWS ONLY;

    RETURN l_ref;
  END shipments;

  -- -------------------------------------------------------------------
  -- Vendor delay ranking
  -- -------------------------------------------------------------------
  FUNCTION vendor_delays(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT vendor_name, delivered_shipments, delayed_shipments,
             avg_delay_days, delay_rate_pct
        FROM v_q2_vendor_delays
       ORDER BY delay_rate_pct DESC, vendor_name
       FETCH FIRST 50 ROWS ONLY;

    RETURN l_ref;
  END vendor_delays;

  -- -------------------------------------------------------------------
  -- Freight by country
  -- -------------------------------------------------------------------
  FUNCTION freight_by_country(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT country_name, shipments_with_freight, total_freight_usd, avg_freight_usd
        FROM v_q4_freight_by_country
       ORDER BY total_freight_usd DESC
       FETCH FIRST 50 ROWS ONLY;

    RETURN l_ref;
  END freight_by_country;

  -- -------------------------------------------------------------------
  -- Price growth per product
  -- -------------------------------------------------------------------
  FUNCTION price_growth(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT item_description, group_code, first_year, last_year,
             first_price, last_price, growth_pct, total_shipments
        FROM v_q1_price_growth
       WHERE growth_pct IS NOT NULL
       ORDER BY growth_pct DESC
       FETCH FIRST 100 ROWS ONLY;

    RETURN l_ref;
  END price_growth;

  -- -------------------------------------------------------------------
  -- Price vs inflation: rows + the correlation is computed here in SQL
  -- (never in Python). CORR over all rows and per product group.
  -- -------------------------------------------------------------------
  FUNCTION price_vs_inflation(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT group_code, yr, avg_price, avg_inflation_pct, n_shipments,
             ROUND(CORR(avg_price, avg_inflation_pct) OVER (), 4)               AS corr_all,
             ROUND(CORR(avg_price, avg_inflation_pct)
                   OVER (PARTITION BY group_code), 4)                           AS corr_group
        FROM v_q5_price_vs_inflation
       ORDER BY group_code, yr;

    RETURN l_ref;
  END price_vs_inflation;

  -- -------------------------------------------------------------------
  -- Yearly price history (used by the forecast chart)
  -- -------------------------------------------------------------------
  FUNCTION yearly_prices(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT group_code, yr, avg_price, n_shipments
        FROM v_yearly_prices
       ORDER BY group_code, yr;

    RETURN l_ref;
  END yearly_prices;

  -- -------------------------------------------------------------------
  -- Forecast rows + which method is the best one for that group
  -- -------------------------------------------------------------------
  FUNCTION forecast(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT f.group_code, f.forecast_year, f.method, f.predicted_price,
             f.mae, f.rmse, f.r2,
             (SELECT MAX(pf.is_best)
                FROM price_forecasts pf
               WHERE pf.group_code   = f.group_code
                 AND pf.forecast_year = f.forecast_year
                 AND pf.method        = f.method)                    AS is_best
        FROM v_q3_forecast f
       ORDER BY f.group_code, f.forecast_year, f.method;

    RETURN l_ref;
  END forecast;

  -- -------------------------------------------------------------------
  -- Which method won on the test years (MAE / RMSE / R2)
  -- -------------------------------------------------------------------
  FUNCTION forecast_compare(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT group_code, method, train_mae, test_mae, test_rmse, test_r2, is_best
        FROM v_forecast_compare
       ORDER BY group_code, method;

    RETURN l_ref;
  END forecast_compare;

  -- -------------------------------------------------------------------
  -- Actual vs predicted on the test years (model results page)
  -- -------------------------------------------------------------------
  FUNCTION forecast_backtest(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT group_code, yr, actual_price, pred_linear, pred_moving_avg
        FROM v_forecast_backtest
       ORDER BY group_code, yr;

    RETURN l_ref;
  END forecast_backtest;

  -- -------------------------------------------------------------------
  -- Alerts (optional status filter: OPEN / RESOLVED)
  -- -------------------------------------------------------------------
  FUNCTION alerts(p_username IN VARCHAR2,
                  p_status   IN VARCHAR2 DEFAULT NULL) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    OPEN l_ref FOR
      SELECT a.alert_id, a.alert_type, a.severity, a.status, a.message,
             a.shipment_id, p.item_description,
             u.username AS resolved_by, a.created_at
        FROM alerts a
        LEFT JOIN products  p ON p.product_id = a.product_id
        LEFT JOIN app_users u ON u.user_id    = a.resolved_by
       WHERE (p_status IS NULL OR a.status = UPPER(p_status))
       ORDER BY CASE WHEN a.status = 'OPEN' THEN 0 ELSE 1 END,
                a.alert_id DESC
       FETCH FIRST 100 ROWS ONLY;

    RETURN l_ref;
  END alerts;

  -- -------------------------------------------------------------------
  -- Data quality: load report
  -- -------------------------------------------------------------------
  FUNCTION load_report(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST');

    OPEN l_ref FOR
      SELECT load_id, source_name, rows_read, rows_loaded, rows_rejected,
             started_at, finished_at, run_by
        FROM load_report
       ORDER BY load_id DESC
       FETCH FIRST 20 ROWS ONLY;

    RETURN l_ref;
  END load_report;

  -- -------------------------------------------------------------------
  -- Data quality: rejected rows with their reasons
  -- -------------------------------------------------------------------
  FUNCTION rejected_rows(p_username IN VARCHAR2,
                         p_rows     IN NUMBER DEFAULT 100) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST');

    OPEN l_ref FOR
      SELECT reject_id, load_id, source_name, source_row_id,
             reason, raw_data, rejected_at
        FROM rejected_rows
       ORDER BY reject_id DESC
       FETCH FIRST NVL(p_rows, 100) ROWS ONLY;

    RETURN l_ref;
  END rejected_rows;

  -- -------------------------------------------------------------------
  -- Users page (ADMIN only)
  -- -------------------------------------------------------------------
  FUNCTION users(p_admin IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_admin, 'ADMIN');

    OPEN l_ref FOR
      SELECT u.user_id, u.username, u.full_name, r.role_name, u.is_active,
             NVL(u.failed_logins, 0) AS failed_logins,
             CASE WHEN u.password_hash IS NULL THEN 'N' ELSE 'Y' END AS has_password,
             u.created_at
        FROM app_users u
        JOIN roles r ON r.role_id = u.role_id
       ORDER BY u.user_id;

    RETURN l_ref;
  END users;

  -- -------------------------------------------------------------------
  -- Audit log (ADMIN only)
  -- -------------------------------------------------------------------
  FUNCTION audit_log(p_admin IN VARCHAR2,
                     p_rows  IN NUMBER DEFAULT 100) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_admin, 'ADMIN');

    OPEN l_ref FOR
      SELECT audit_id, table_name, record_id, action,
             old_value, new_value, changed_by, changed_at
        FROM audit_log
       ORDER BY audit_id DESC
       FETCH FIRST NVL(p_rows, 100) ROWS ONLY;

    RETURN l_ref;
  END audit_log;

  -- -------------------------------------------------------------------
  -- Drop-down lists for the forms
  -- -------------------------------------------------------------------
  FUNCTION lookups(p_username IN VARCHAR2,
                   p_kind     IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');

    IF UPPER(p_kind) = 'COUNTRY' THEN
      OPEN l_ref FOR
        SELECT country_id, country_name, region
          FROM countries
         ORDER BY country_name;

    ELSIF UPPER(p_kind) = 'VENDOR' THEN
      OPEN l_ref FOR
        SELECT vendor_id, vendor_name
          FROM vendors
         ORDER BY vendor_name;

    ELSIF UPPER(p_kind) = 'PRODUCT' THEN
      OPEN l_ref FOR
        SELECT product_id, item_description, group_code
          FROM products
         ORDER BY item_description;

    ELSE
      RAISE_APPLICATION_ERROR(-20050,
        'Unknown lookup kind ''' || p_kind || '''. Use COUNTRY, VENDOR or PRODUCT.');
    END IF;

    RETURN l_ref;
  END lookups;

END pkg_web;
/


-- ---------------------------------------------------------------------
-- 4. Grants: the web user can call the packages and nothing else.
--    Run as PHARMA (the packages are owned by PHARMA).
--    No SELECT on tables or views is given to PHARMA_WEB.
--
--    The block first checks that the user exists, so the whole script
--    can still be run before PART 0; it just prints a warning instead
--    of stopping with ORA-01917.
-- ---------------------------------------------------------------------
DECLARE
  l_exists NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_exists
    FROM all_users
   WHERE username = 'PHARMA_WEB';

  IF l_exists = 0 THEN
    DBMS_OUTPUT.PUT_LINE('WARNING: user PHARMA_WEB does not exist - run PART 0 as SYSTEM first.');
    DBMS_OUTPUT.PUT_LINE('         Skipping the GRANT statements.');
  ELSE
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_auth     TO pharma_web';
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_web      TO pharma_web';
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_supply   TO pharma_web';
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_users    TO pharma_web';
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_forecast TO pharma_web';
    DBMS_OUTPUT.PUT_LINE('EXECUTE granted on pkg_auth, pkg_web, pkg_supply, pkg_users, pkg_forecast to PHARMA_WEB.');
  END IF;
END;
/


-- ---------------------------------------------------------------------
-- 5. DEMO PASSWORDS (only for the class demo - change them for real use)
--    Each line is a normal PL/SQL call, ADMIN role required by set_password,
--    so we pass admin1 as the acting admin (it has the ADMIN role).
--    Run as PHARMA:
-- ---------------------------------------------------------------------
BEGIN
  pkg_auth.set_password('admin1',   'admin1',   'Admin1234!');
  pkg_auth.set_password('admin1',   'analyst1', 'Analyst1234!');
  pkg_auth.set_password('admin1',   'pharm1',   'Pharm1234!');
END;
/


-- =====================================================================
-- 6. TEST QUERIES  (run them one by one in SQL Developer)
--    Run the login tests as PHARMA. The ref-cursor tests also work as
--    PHARMA_WEB, which proves the EXECUTE-only grant is enough.
--    If you log in as PHARMA_WEB, first run this so unqualified names
--    (pkg_web, pkg_auth) are found:
--       ALTER SESSION SET CURRENT_SCHEMA = PHARMA;
--    It only changes name lookup - it does NOT give access to tables.
-- ---------------------------------------------------------------------
--  a) password length rule, expect ORA-20032:
--       BEGIN pkg_auth.set_password('admin1','analyst1','short'); END;
--       /
--
--  b) wrong password, expect ORA-20030 "Invalid username or password."
--       BEGIN
--         DBMS_OUTPUT.PUT_LINE(pkg_auth.login('analyst1','wrong-pass'));
--       END;
--       /
--
--  c) correct login, expect ANALYST:
--       BEGIN
--         DBMS_OUTPUT.PUT_LINE(pkg_auth.login('analyst1','Analyst1234!'));
--       END;
--       /
--
--  d) inactive account, expect ORA-20002 "account ... is inactive":
--       BEGIN
--         DBMS_OUTPUT.PUT_LINE(pkg_auth.login('old_pharm','Pharm1234!'));
--       END;
--       /
--
--  e) ref-cursor functions: declare a cursor variable, call, print.
--     KPI row, expect total_shipments=10217, delayed_shipments=1185,
--     delay_rate_pct=11.60, open_alerts=1, hrdt_price=3.2789,
--     arv_price=0.2189:
--       VARIABLE rc REFCURSOR
--       EXEC :rc := pkg_web.kpis('admin1');
--       PRINT rc
--
--  f) shipments for Rwanda, expect 10 rows, all COUNTRY_NAME='Rwanda':
--       VARIABLE rc REFCURSOR
--       EXEC :rc := pkg_web.shipments('pharm1','Rwanda',NULL,10);
--       PRINT rc
--
--  g) country drop-down, expect 193 rows:
--       VARIABLE rc REFCURSOR
--       EXEC :rc := pkg_web.lookups('pharm1','COUNTRY');
--       PRINT rc
--
--  h) PHARMACIST tries the Users page, expect ORA-20003:
--       VARIABLE rc REFCURSOR
--       EXEC :rc := pkg_web.users('pharm1');
--       PRINT rc
--
--  i) ANALYST tries the audit log, expect ORA-20003:
--       VARIABLE rc REFCURSOR
--       EXEC :rc := pkg_web.audit_log('analyst1',10);
--       PRINT rc
--
--  j) lockout: run statement b five times, then
--       SELECT is_active, failed_logins FROM app_users WHERE username='analyst1';
--     expect is_active='N', failed_logins=5 and the 5th call raised ORA-20031.
--
--  k) unlock analyst1 again (ADMIN task):
--       BEGIN pkg_users.set_active('admin1','analyst1','Y'); END;
--       /
--       BEGIN pkg_auth.set_password('admin1','analyst1','Analyst1234!'); END;
--       /
--
--  l) audit trail, expect LOGIN / DENIED / password rows:
--       SELECT audit_id, action, record_id, new_value, changed_by
--         FROM audit_log
--        WHERE table_name='APP_USERS'
--        ORDER BY audit_id DESC
--        FETCH FIRST 10 ROWS ONLY;
-- =====================================================================
