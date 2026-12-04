-- ============================================================
-- File: 05_security_and_automation.sql
-- Purpose: Session authentication, role enforcement and triggers
-- ============================================================

SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

DECLARE
    l_column_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO l_column_count
    FROM USER_TAB_COLUMNS
    WHERE table_name = 'APP_USERS'
      AND column_name = 'PASSWORD_SALT';

    IF l_column_count = 0 THEN
        EXECUTE IMMEDIATE
            'ALTER TABLE APP_USERS ADD (password_salt VARCHAR2(32))';
    END IF;
END;
/

DECLARE
    l_table_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO l_table_count
    FROM USER_TABLES
    WHERE table_name = 'WATER_LEVEL_THRESHOLDS';

    IF l_table_count = 0 THEN
        EXECUTE IMMEDIATE q'~
            CREATE TABLE WATER_LEVEL_THRESHOLDS (
                threshold_id NUMBER GENERATED ALWAYS AS IDENTITY,
                station_id NUMBER NOT NULL,
                source_batch_id NUMBER,
                low_critical_m NUMBER(12,4) NOT NULL,
                low_warning_m NUMBER(12,4) NOT NULL,
                high_warning_m NUMBER(12,4) NOT NULL,
                high_critical_m NUMBER(12,4) NOT NULL,
                is_active CHAR(1) DEFAULT 'Y' NOT NULL,
                configured_by_user_id NUMBER,
                configured_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
                CONSTRAINT pk_water_level_thresholds PRIMARY KEY (threshold_id),
                CONSTRAINT uq_water_threshold_station UNIQUE (station_id),
                CONSTRAINT fk_threshold_station
                    FOREIGN KEY (station_id) REFERENCES STATIONS(station_id),
                CONSTRAINT fk_threshold_batch
                    FOREIGN KEY (source_batch_id) REFERENCES IMPORT_BATCHES(batch_id),
                CONSTRAINT fk_threshold_user
                    FOREIGN KEY (configured_by_user_id) REFERENCES APP_USERS(user_id),
                CONSTRAINT ck_threshold_active CHECK (is_active IN ('Y', 'N')),
                CONSTRAINT ck_threshold_order CHECK (
                    low_critical_m < low_warning_m
                    AND low_warning_m < high_warning_m
                    AND high_warning_m < high_critical_m
                )
            )
        ~';
    END IF;
END;
/

CREATE OR REPLACE PACKAGE PKG_SECURITY AS
    PROCEDURE initialize_admin (
        p_password IN VARCHAR2
    );

    FUNCTION login (
        p_username IN VARCHAR2,
        p_password IN VARCHAR2
    ) RETURN NUMBER;

    PROCEDURE logout;

    FUNCTION current_user_id RETURN NUMBER;

    PROCEDURE require_any_role (
        p_role1 IN VARCHAR2,
        p_role2 IN VARCHAR2 DEFAULT NULL,
        p_role3 IN VARCHAR2 DEFAULT NULL,
        p_role4 IN VARCHAR2 DEFAULT NULL
    );

    PROCEDURE create_app_user (
        p_username IN VARCHAR2,
        p_email IN VARCHAR2,
        p_role_name IN VARCHAR2,
        p_password IN VARCHAR2
    );

    PROCEDURE set_account_status (
        p_user_id IN NUMBER,
        p_status IN VARCHAR2
    );

    PROCEDURE write_audit (
        p_action_type IN VARCHAR2,
        p_entity_name IN VARCHAR2,
        p_entity_id IN VARCHAR2,
        p_old_values IN CLOB,
        p_new_values IN CLOB,
        p_action_description IN VARCHAR2
    );

    FUNCTION is_bootstrap_authorized RETURN BOOLEAN;
    FUNCTION is_audit_write_authorized RETURN BOOLEAN;
END PKG_SECURITY;
/

CREATE OR REPLACE PACKAGE BODY PKG_SECURITY AS
    g_current_user_id NUMBER;
    g_current_user_role APP_ROLES.role_name%TYPE;
    g_bootstrap_authorized BOOLEAN := FALSE;
    g_audit_write_authorized BOOLEAN := FALSE;

    FUNCTION password_hash (
        p_password IN VARCHAR2,
        p_salt IN VARCHAR2
    ) RETURN VARCHAR2 IS
        l_hash VARCHAR2(64);
    BEGIN
        SELECT LOWER(RAWTOHEX(STANDARD_HASH(p_salt || p_password, 'SHA256')))
        INTO l_hash
        FROM dual;

        RETURN l_hash;
    END password_hash;

    PROCEDURE initialize_admin(p_password IN VARCHAR2) IS
        l_user_count NUMBER;
        l_user_id NUMBER;
        l_role_id NUMBER;
        l_salt VARCHAR2(32);
        l_hash VARCHAR2(64);
    BEGIN
        IF p_password IS NULL OR LENGTH(p_password) < 12 THEN
            RAISE_APPLICATION_ERROR(
                -20040,
                'Admin password must contain at least 12 characters.'
            );
        END IF;

        SELECT COUNT(*)
        INTO l_user_count
        FROM APP_USERS;

        l_salt := LOWER(RAWTOHEX(SYS_GUID()));
        l_hash := password_hash(p_password, l_salt);

        IF l_user_count = 0 THEN
            SELECT role_id
            INTO l_role_id
            FROM APP_ROLES
            WHERE role_name = 'ADMIN';

            g_bootstrap_authorized := TRUE;

            INSERT INTO APP_USERS (
                username,
                email,
                password_hash,
                password_salt,
                role_id,
                account_status
            )
            VALUES (
                'burera_admin',
                'admin@burera.local',
                l_hash,
                l_salt,
                l_role_id,
                'ACTIVE'
            )
            RETURNING user_id INTO l_user_id;

        ELSIF l_user_count = 1 THEN
            SELECT user_id
            INTO l_user_id
            FROM APP_USERS
            WHERE username = 'burera_admin'
              AND password_hash = 'TEMPORARY_HASH_TO_REPLACE'
            FOR UPDATE;

            g_bootstrap_authorized := TRUE;

            UPDATE APP_USERS
            SET password_hash = l_hash,
                password_salt = l_salt,
                account_status = 'ACTIVE'
            WHERE user_id = l_user_id;

        ELSE
            RAISE_APPLICATION_ERROR(
                -20041,
                'Admin initialization is allowed only before app users are created.'
            );
        END IF;

        g_bootstrap_authorized := FALSE;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_bootstrap_authorized := FALSE;
            RAISE_APPLICATION_ERROR(
                -20042,
                'The bootstrap admin account or ADMIN role is missing.'
            );
        WHEN OTHERS THEN
            g_bootstrap_authorized := FALSE;
            RAISE;
    END initialize_admin;

    FUNCTION login (
        p_username IN VARCHAR2,
        p_password IN VARCHAR2
    ) RETURN NUMBER IS
        l_user_id APP_USERS.user_id%TYPE;
        l_hash APP_USERS.password_hash%TYPE;
        l_salt APP_USERS.password_salt%TYPE;
        l_status APP_USERS.account_status%TYPE;
        l_role_name APP_ROLES.role_name%TYPE;
    BEGIN
        g_current_user_id := NULL;
        g_current_user_role := NULL;

        IF TRIM(p_username) IS NULL OR p_password IS NULL THEN
            RAISE_APPLICATION_ERROR(-20043, 'Username and password are required.');
        END IF;

        SELECT u.user_id, u.password_hash, u.password_salt,
               u.account_status, r.role_name
        INTO l_user_id, l_hash, l_salt, l_status, l_role_name
        FROM APP_USERS u
        JOIN APP_ROLES r ON r.role_id = u.role_id
        WHERE u.username = TRIM(p_username);

        IF l_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20044, 'This application account is inactive.');
        END IF;

        IF l_salt IS NULL
           OR password_hash(p_password, l_salt) <> LOWER(l_hash) THEN
            RAISE_APPLICATION_ERROR(-20045, 'Invalid username or password.');
        END IF;

        g_current_user_id := l_user_id;
        g_current_user_role := l_role_name;

        write_audit(
            'LOGIN',
            'APP_USERS',
            TO_CHAR(l_user_id),
            NULL,
            NULL,
            'Application user signed in.'
        );

        RETURN l_user_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20045, 'Invalid username or password.');
    END login;

    PROCEDURE logout IS
        l_user_id NUMBER := g_current_user_id;
    BEGIN
        IF l_user_id IS NOT NULL THEN
            write_audit(
                'LOGOUT',
                'APP_USERS',
                TO_CHAR(l_user_id),
                NULL,
                NULL,
                'Application user signed out.'
            );
        END IF;

        g_current_user_id := NULL;
        g_current_user_role := NULL;
    END logout;

    FUNCTION current_user_id RETURN NUMBER IS
    BEGIN
        RETURN g_current_user_id;
    END current_user_id;

    PROCEDURE require_any_role (
        p_role1 IN VARCHAR2,
        p_role2 IN VARCHAR2 DEFAULT NULL,
        p_role3 IN VARCHAR2 DEFAULT NULL,
        p_role4 IN VARCHAR2 DEFAULT NULL
    ) IS
        l_role_name APP_ROLES.role_name%TYPE;
        l_account_status APP_USERS.account_status%TYPE;
    BEGIN
        IF g_current_user_id IS NULL THEN
            RAISE_APPLICATION_ERROR(
                -20046,
                'Sign in through PKG_SECURITY.login before performing this action.'
            );
        END IF;

        SELECT r.role_name, u.account_status
        INTO l_role_name, l_account_status
        FROM APP_USERS u
        JOIN APP_ROLES r ON r.role_id = u.role_id
        WHERE u.user_id = g_current_user_id;

        IF l_account_status <> 'ACTIVE' THEN
            g_current_user_id := NULL;
            g_current_user_role := NULL;
            RAISE_APPLICATION_ERROR(
                -20044,
                'This application account is inactive.'
            );
        END IF;

        g_current_user_role := l_role_name;

        IF l_role_name <> UPPER(p_role1)
           AND (p_role2 IS NULL OR l_role_name <> UPPER(p_role2))
           AND (p_role3 IS NULL OR l_role_name <> UPPER(p_role3))
           AND (p_role4 IS NULL OR l_role_name <> UPPER(p_role4)) THEN
            RAISE_APPLICATION_ERROR(
                -20047,
                'Your application role is not permitted to perform this action.'
            );
        END IF;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_current_user_id := NULL;
            g_current_user_role := NULL;
            RAISE_APPLICATION_ERROR(
                -20046,
                'The signed-in application account no longer exists.'
            );
    END require_any_role;

    PROCEDURE create_app_user (
        p_username IN VARCHAR2,
        p_email IN VARCHAR2,
        p_role_name IN VARCHAR2,
        p_password IN VARCHAR2
    ) IS
        l_role_id APP_ROLES.role_id%TYPE;
        l_user_id APP_USERS.user_id%TYPE;
        l_salt VARCHAR2(32);
        l_hash VARCHAR2(64);
        l_duplicates NUMBER;
    BEGIN
        require_any_role('ADMIN');

        IF TRIM(p_username) IS NULL
           OR TRIM(p_email) IS NULL
           OR p_password IS NULL
           OR LENGTH(p_password) < 12 THEN
            RAISE_APPLICATION_ERROR(
                -20048,
                'Username, email and a password of at least 12 characters are required.'
            );
        END IF;

        SELECT COUNT(*)
        INTO l_duplicates
        FROM APP_USERS
        WHERE username = TRIM(p_username)
           OR email = TRIM(p_email);

        IF l_duplicates > 0 THEN
            RAISE_APPLICATION_ERROR(
                -20049,
                'Username or email is already assigned to an application user.'
            );
        END IF;

        BEGIN
            SELECT role_id
            INTO l_role_id
            FROM APP_ROLES
            WHERE role_name = UPPER(TRIM(p_role_name));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20050, 'Requested application role does not exist.');
        END;

        l_salt := LOWER(RAWTOHEX(SYS_GUID()));
        l_hash := password_hash(p_password, l_salt);

        INSERT INTO APP_USERS (
            username,
            email,
            password_hash,
            password_salt,
            role_id,
            account_status
        )
        VALUES (
            TRIM(p_username),
            TRIM(p_email),
            l_hash,
            l_salt,
            l_role_id,
            'ACTIVE'
        )
        RETURNING user_id INTO l_user_id;

        write_audit(
            'INSERT',
            'APP_USERS',
            TO_CHAR(l_user_id),
            NULL,
            'username=' || TRIM(p_username) || '; role=' || UPPER(TRIM(p_role_name)),
            'Application user created.'
        );
    END create_app_user;

    PROCEDURE set_account_status (
        p_user_id IN NUMBER,
        p_status IN VARCHAR2
    ) IS
        l_target_role APP_ROLES.role_name%TYPE;
        l_active_admins NUMBER;
    BEGIN
        require_any_role('ADMIN');

        IF p_status IS NULL
           OR UPPER(p_status) NOT IN ('ACTIVE', 'INACTIVE', 'LOCKED') THEN
            RAISE_APPLICATION_ERROR(
                -20051,
                'Account status must be ACTIVE, INACTIVE or LOCKED.'
            );
        END IF;

        IF p_user_id = g_current_user_id
           AND UPPER(p_status) <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(
                -20052,
                'You cannot deactivate or lock your own signed-in account.'
            );
        END IF;

        SELECT r.role_name
        INTO l_target_role
        FROM APP_USERS u
        JOIN APP_ROLES r ON r.role_id = u.role_id
        WHERE u.user_id = p_user_id;

        IF l_target_role = 'ADMIN' AND UPPER(p_status) <> 'ACTIVE' THEN
            SELECT COUNT(*)
            INTO l_active_admins
            FROM APP_USERS u
            JOIN APP_ROLES r ON r.role_id = u.role_id
            WHERE r.role_name = 'ADMIN'
              AND u.account_status = 'ACTIVE'
              AND u.user_id <> p_user_id;

            IF l_active_admins = 0 THEN
                RAISE_APPLICATION_ERROR(
                    -20053,
                    'The last active administrator cannot be deactivated or locked.'
                );
            END IF;
        END IF;

        UPDATE APP_USERS
        SET account_status = UPPER(p_status)
        WHERE user_id = p_user_id;

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20054, 'Application user was not found.');
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20054, 'Application user was not found.');
    END set_account_status;

    PROCEDURE write_audit (
        p_action_type IN VARCHAR2,
        p_entity_name IN VARCHAR2,
        p_entity_id IN VARCHAR2,
        p_old_values IN CLOB,
        p_new_values IN CLOB,
        p_action_description IN VARCHAR2
    ) IS
    BEGIN
        IF g_current_user_id IS NULL THEN
            IF NOT g_bootstrap_authorized THEN
                RAISE_APPLICATION_ERROR(
                    -20046,
                    'Audit entries require an authenticated application session.'
                );
            END IF;
        ELSIF g_current_user_role IS NULL THEN
            RAISE_APPLICATION_ERROR(
                -20046,
                'Audit entries require an authenticated application session.'
            );
        END IF;

        g_audit_write_authorized := TRUE;

        INSERT INTO AUDIT_LOG (
            user_id,
            action_type,
            entity_name,
            entity_id,
            old_values,
            new_values,
            action_description,
            performed_at
        )
        VALUES (
            g_current_user_id,
            UPPER(p_action_type),
            p_entity_name,
            p_entity_id,
            p_old_values,
            p_new_values,
            p_action_description,
            SYSTIMESTAMP
        );

        g_audit_write_authorized := FALSE;
    EXCEPTION
        WHEN OTHERS THEN
            g_audit_write_authorized := FALSE;
            RAISE;
    END write_audit;

    FUNCTION is_bootstrap_authorized RETURN BOOLEAN IS
    BEGIN
        RETURN g_bootstrap_authorized;
    END is_bootstrap_authorized;

    FUNCTION is_audit_write_authorized RETURN BOOLEAN IS
    BEGIN
        RETURN g_audit_write_authorized;
    END is_audit_write_authorized;
END PKG_SECURITY;
/

CREATE OR REPLACE TRIGGER TRG_APP_ROLES_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON APP_ROLES
BEGIN
    PKG_SECURITY.require_any_role('ADMIN');
END;
/

CREATE OR REPLACE TRIGGER TRG_APP_USERS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON APP_USERS
BEGIN
    IF NOT PKG_SECURITY.is_bootstrap_authorized THEN
        PKG_SECURITY.require_any_role('ADMIN');
    END IF;
END;
/

CREATE OR REPLACE TRIGGER TRG_APP_USERS_AUDIT
AFTER UPDATE OF username, email, role_id, account_status ON APP_USERS
FOR EACH ROW
BEGIN
    IF :OLD.username <> :NEW.username
       OR :OLD.email <> :NEW.email
       OR :OLD.role_id <> :NEW.role_id
       OR :OLD.account_status <> :NEW.account_status THEN
        PKG_SECURITY.write_audit(
            'UPDATE',
            'APP_USERS',
            TO_CHAR(:NEW.user_id),
            'username=' || :OLD.username
                || '; email=' || :OLD.email
                || '; role_id=' || :OLD.role_id
                || '; status=' || :OLD.account_status,
            'username=' || :NEW.username
                || '; email=' || :NEW.email
                || '; role_id=' || :NEW.role_id
                || '; status=' || :NEW.account_status,
            'Application user details changed.'
        );
    END IF;
END;
/

CREATE OR REPLACE TRIGGER TRG_STATIONS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON STATIONS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN');
END;
/

CREATE OR REPLACE TRIGGER TRG_DATA_SOURCES_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON DATA_SOURCES
BEGIN
    PKG_SECURITY.require_any_role('ADMIN');
END;
/

CREATE OR REPLACE TRIGGER TRG_IMPORT_BATCHES_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON IMPORT_BATCHES
BEGIN
    PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');
END;
/

CREATE OR REPLACE TRIGGER TRG_IMPORT_BATCH_LIFECYCLE
BEFORE INSERT OR UPDATE ON IMPORT_BATCHES
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        IF :NEW.batch_status = 'PROCESSING' THEN
            :NEW.started_at := SYSTIMESTAMP;
        ELSIF :NEW.batch_status IN ('COMPLETED', 'FAILED') THEN
            :NEW.started_at := SYSTIMESTAMP;
            :NEW.completed_at := SYSTIMESTAMP;
        END IF;
    ELSIF :NEW.batch_status <> :OLD.batch_status THEN
        IF :OLD.batch_status = 'PENDING'
           AND :NEW.batch_status IN ('PROCESSING', 'FAILED') THEN
            :NEW.started_at := SYSTIMESTAMP;
        ELSIF :OLD.batch_status = 'PROCESSING'
              AND :NEW.batch_status IN ('COMPLETED', 'FAILED') THEN
            :NEW.completed_at := SYSTIMESTAMP;
        ELSE
            RAISE_APPLICATION_ERROR(
                -20055,
                'Import batch status cannot move from '
                || :OLD.batch_status || ' to ' || :NEW.batch_status || '.'
            );
        END IF;
    END IF;
END;
/

CREATE OR REPLACE TRIGGER TRG_IMPORT_BATCH_AUDIT
AFTER INSERT OR UPDATE OF batch_status ON IMPORT_BATCHES
FOR EACH ROW
BEGIN
    IF INSERTING OR :NEW.batch_status <> :OLD.batch_status THEN
        PKG_SECURITY.write_audit(
            CASE WHEN INSERTING THEN 'INSERT' ELSE 'UPDATE' END,
            'IMPORT_BATCHES',
            TO_CHAR(:NEW.batch_id),
            CASE WHEN INSERTING THEN NULL
                 ELSE 'status=' || :OLD.batch_status END,
            'file=' || :NEW.file_name
                || '; source_id=' || :NEW.source_id
                || '; status=' || :NEW.batch_status,
            'Import batch lifecycle changed.'
        );
    END IF;
END;
/

CREATE OR REPLACE TRIGGER TRG_STAGING_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON STAGING_WATER_LEVELS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');
END;
/

CREATE OR REPLACE TRIGGER TRG_WATER_READINGS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON WATER_LEVEL_READINGS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');
END;
/

CREATE OR REPLACE TRIGGER TRG_WATER_READINGS_AUDIT
FOR INSERT OR UPDATE OR DELETE ON WATER_LEVEL_READINGS
COMPOUND TRIGGER
    g_action VARCHAR2(10);
    g_row_count PLS_INTEGER := 0;
    g_old_count PLS_INTEGER := 0;
    g_new_count PLS_INTEGER := 0;
    g_min_reading_id NUMBER;
    g_max_reading_id NUMBER;
    g_old_min_at TIMESTAMP;
    g_old_max_at TIMESTAMP;
    g_new_min_at TIMESTAMP;
    g_new_max_at TIMESTAMP;
    g_old_min_level NUMBER;
    g_old_max_level NUMBER;
    g_new_min_level NUMBER;
    g_new_max_level NUMBER;

    PROCEDURE record_values (
        p_reading_id IN NUMBER,
        p_observed_at IN TIMESTAMP,
        p_water_level_m IN NUMBER,
        p_is_old IN BOOLEAN
    ) IS
    BEGIN
        IF g_min_reading_id IS NULL OR p_reading_id < g_min_reading_id THEN
            g_min_reading_id := p_reading_id;
        END IF;
        IF g_max_reading_id IS NULL OR p_reading_id > g_max_reading_id THEN
            g_max_reading_id := p_reading_id;
        END IF;

        IF p_is_old THEN
            g_old_count := g_old_count + 1;
            IF g_old_min_at IS NULL OR p_observed_at < g_old_min_at THEN
                g_old_min_at := p_observed_at;
            END IF;
            IF g_old_max_at IS NULL OR p_observed_at > g_old_max_at THEN
                g_old_max_at := p_observed_at;
            END IF;
            IF g_old_min_level IS NULL OR p_water_level_m < g_old_min_level THEN
                g_old_min_level := p_water_level_m;
            END IF;
            IF g_old_max_level IS NULL OR p_water_level_m > g_old_max_level THEN
                g_old_max_level := p_water_level_m;
            END IF;
        ELSE
            g_new_count := g_new_count + 1;
            IF g_new_min_at IS NULL OR p_observed_at < g_new_min_at THEN
                g_new_min_at := p_observed_at;
            END IF;
            IF g_new_max_at IS NULL OR p_observed_at > g_new_max_at THEN
                g_new_max_at := p_observed_at;
            END IF;
            IF g_new_min_level IS NULL OR p_water_level_m < g_new_min_level THEN
                g_new_min_level := p_water_level_m;
            END IF;
            IF g_new_max_level IS NULL OR p_water_level_m > g_new_max_level THEN
                g_new_max_level := p_water_level_m;
            END IF;
        END IF;
    END record_values;

    FUNCTION values_summary (
        p_row_count IN PLS_INTEGER,
        p_min_at IN TIMESTAMP,
        p_max_at IN TIMESTAMP,
        p_min_level IN NUMBER,
        p_max_level IN NUMBER
    ) RETURN VARCHAR2 IS
    BEGIN
        RETURN 'rows=' || p_row_count
            || '; observed_at_range='
            || TO_CHAR(p_min_at, 'YYYY-MM-DD"T"HH24:MI:SS')
            || '..'
            || TO_CHAR(p_max_at, 'YYYY-MM-DD"T"HH24:MI:SS')
            || '; water_level_range_m='
            || TO_CHAR(
                p_min_level,
                'FM999999990D0000',
                'NLS_NUMERIC_CHARACTERS=''.,'''
            )
            || '..'
            || TO_CHAR(
                p_max_level,
                'FM999999990D0000',
                'NLS_NUMERIC_CHARACTERS=''.,'''
            );
    END values_summary;

    BEFORE STATEMENT IS
    BEGIN
        IF INSERTING THEN
            g_action := 'INSERT';
        ELSIF UPDATING THEN
            g_action := 'UPDATE';
        ELSE
            g_action := 'DELETE';
        END IF;
    END BEFORE STATEMENT;

    AFTER EACH ROW IS
    BEGIN
        g_row_count := g_row_count + 1;
        IF DELETING OR UPDATING THEN
            record_values(
                :OLD.reading_id,
                :OLD.observed_at,
                :OLD.water_level_m,
                TRUE
            );
        END IF;
        IF INSERTING OR UPDATING THEN
            record_values(
                :NEW.reading_id,
                :NEW.observed_at,
                :NEW.water_level_m,
                FALSE
            );
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        l_old_values VARCHAR2(1000);
        l_new_values VARCHAR2(1000);
        l_entity_id VARCHAR2(100);
    BEGIN
        IF g_row_count > 0 THEN
            IF g_old_count > 0 THEN
                l_old_values := values_summary(
                    g_old_count,
                    g_old_min_at,
                    g_old_max_at,
                    g_old_min_level,
                    g_old_max_level
                );
            END IF;
            IF g_new_count > 0 THEN
                l_new_values := values_summary(
                    g_new_count,
                    g_new_min_at,
                    g_new_max_at,
                    g_new_min_level,
                    g_new_max_level
                );
            END IF;

            IF g_row_count = 1 THEN
                l_entity_id := TO_CHAR(g_min_reading_id);
            ELSE
                l_entity_id := 'bulk:' || g_row_count || ':'
                    || g_min_reading_id || '-' || g_max_reading_id;
            END IF;

            PKG_SECURITY.write_audit(
                g_action,
                'WATER_LEVEL_READINGS',
                l_entity_id,
                l_old_values,
                l_new_values,
                'Water-level reading DML summarized by statement.'
            );
        END IF;
    END AFTER STATEMENT;
END TRG_WATER_READINGS_AUDIT;
/

CREATE OR REPLACE TRIGGER TRG_REJECTED_RECORDS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON REJECTED_RECORDS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');
END;
/

CREATE OR REPLACE TRIGGER TRG_IMPORT_REPORTS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON IMPORT_REPORTS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');
END;
/

CREATE OR REPLACE TRIGGER TRG_FORECAST_METHODS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON FORECAST_METHODS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN');
END;
/

CREATE OR REPLACE TRIGGER TRG_FORECAST_RUNS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON FORECAST_RUNS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN', 'ANALYST');
END;
/

CREATE OR REPLACE TRIGGER TRG_FORECASTS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON FORECASTS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN', 'ANALYST');
END;
/

CREATE OR REPLACE TRIGGER TRG_FORECASTS_AUDIT
AFTER INSERT OR UPDATE OR DELETE ON FORECASTS
FOR EACH ROW
BEGIN
    PKG_SECURITY.write_audit(
        CASE
            WHEN INSERTING THEN 'INSERT'
            WHEN UPDATING THEN 'UPDATE'
            ELSE 'DELETE'
        END,
        'FORECASTS',
        TO_CHAR(CASE WHEN DELETING THEN :OLD.forecast_id ELSE :NEW.forecast_id END),
        CASE
            WHEN INSERTING THEN NULL
            ELSE 'run_id=' || :OLD.run_id
                || '; target_at='
                || TO_CHAR(:OLD.target_at, 'YYYY-MM-DD"T"HH24:MI:SS')
                || '; predicted_level_m=' || TO_CHAR(:OLD.predicted_level_m)
                || '; lower_bound_m=' || TO_CHAR(:OLD.lower_bound_m)
                || '; upper_bound_m=' || TO_CHAR(:OLD.upper_bound_m)
        END,
        CASE
            WHEN DELETING THEN NULL
            ELSE 'run_id=' || :NEW.run_id
                || '; target_at='
                || TO_CHAR(:NEW.target_at, 'YYYY-MM-DD"T"HH24:MI:SS')
                || '; predicted_level_m=' || TO_CHAR(:NEW.predicted_level_m)
                || '; lower_bound_m=' || TO_CHAR(:NEW.lower_bound_m)
                || '; upper_bound_m=' || TO_CHAR(:NEW.upper_bound_m)
                || '; confidence_level=' || TO_CHAR(:NEW.confidence_level)
        END,
        'Forecast values changed.'
    );
END;
/

CREATE OR REPLACE TRIGGER TRG_THRESHOLDS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON WATER_LEVEL_THRESHOLDS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN');
END;
/

CREATE OR REPLACE TRIGGER TRG_RISK_ALERTS_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON RISK_ALERTS
BEGIN
    PKG_SECURITY.require_any_role('ADMIN', 'ANALYST', 'OPERATOR');
END;
/

CREATE OR REPLACE TRIGGER TRG_RISK_ALERT_INSERT_AUDIT
AFTER INSERT ON RISK_ALERTS
FOR EACH ROW
BEGIN
    PKG_SECURITY.write_audit(
        'INSERT',
        'RISK_ALERTS',
        TO_CHAR(:NEW.alert_id),
        NULL,
        'station_id=' || :NEW.station_id
            || '; reading_id=' || :NEW.reading_id
            || '; forecast_id=' || :NEW.forecast_id
            || '; alert_type=' || :NEW.alert_type
            || '; severity=' || :NEW.severity
            || '; status=' || :NEW.alert_status
            || '; message=' || SUBSTR(:NEW.alert_message, 1, 500),
        'Risk alert generated.'
    );
END;
/

CREATE OR REPLACE TRIGGER TRG_AUDIT_LOG_GUARD
BEFORE INSERT OR UPDATE OR DELETE ON AUDIT_LOG
BEGIN
    IF INSERTING AND PKG_SECURITY.is_audit_write_authorized THEN
        NULL;
    ELSIF UPDATING OR DELETING THEN
        RAISE_APPLICATION_ERROR(
            -20056,
            'Audit history cannot be changed or deleted.'
        );
    ELSE
        RAISE_APPLICATION_ERROR(
            -20057,
            'Audit history can only be written by system packages and triggers.'
        );
    END IF;
END;
/

CREATE OR REPLACE TRIGGER TRG_READING_ALERTS
AFTER INSERT ON WATER_LEVEL_READINGS
FOR EACH ROW
DECLARE
    l_threshold WATER_LEVEL_THRESHOLDS%ROWTYPE;
    l_has_threshold BOOLEAN := TRUE;
    l_alert_type RISK_ALERTS.alert_type%TYPE;
    l_severity RISK_ALERTS.severity%TYPE;
    l_threshold_value NUMBER;
    l_threshold_label VARCHAR2(50);
    l_open_alerts NUMBER;
BEGIN
    BEGIN
        SELECT *
        INTO l_threshold
        FROM WATER_LEVEL_THRESHOLDS
        WHERE station_id = :NEW.station_id
          AND is_active = 'Y';
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            l_has_threshold := FALSE;
    END;

    IF l_has_threshold THEN
        IF :NEW.water_level_m <= l_threshold.low_critical_m THEN
            l_alert_type := 'LOW_WATER_LEVEL';
            l_severity := 'CRITICAL';
            l_threshold_value := l_threshold.low_critical_m;
            l_threshold_label := 'low critical';
        ELSIF :NEW.water_level_m <= l_threshold.low_warning_m THEN
            l_alert_type := 'LOW_WATER_LEVEL';
            l_severity := 'HIGH';
            l_threshold_value := l_threshold.low_warning_m;
            l_threshold_label := 'low warning';
        ELSIF :NEW.water_level_m >= l_threshold.high_critical_m THEN
            l_alert_type := 'HIGH_WATER_LEVEL';
            l_severity := 'CRITICAL';
            l_threshold_value := l_threshold.high_critical_m;
            l_threshold_label := 'high critical';
        ELSIF :NEW.water_level_m >= l_threshold.high_warning_m THEN
            l_alert_type := 'HIGH_WATER_LEVEL';
            l_severity := 'HIGH';
            l_threshold_value := l_threshold.high_warning_m;
            l_threshold_label := 'high warning';
        END IF;

        IF l_alert_type IS NOT NULL THEN
            SELECT COUNT(*)
            INTO l_open_alerts
            FROM RISK_ALERTS
            WHERE station_id = :NEW.station_id
              AND alert_type = l_alert_type
              AND alert_status IN ('OPEN', 'ACKNOWLEDGED');

            IF l_open_alerts = 0 THEN
                BEGIN
                    INSERT INTO RISK_ALERTS (
                        station_id,
                        reading_id,
                        alert_type,
                        severity,
                        alert_message,
                        alert_status
                    )
                    VALUES (
                        :NEW.station_id,
                        :NEW.reading_id,
                        l_alert_type,
                        l_severity,
                        'Observed level '
                        || TO_CHAR(
                            :NEW.water_level_m,
                            'FM999999990D0000',
                            'NLS_NUMERIC_CHARACTERS=''.,'''
                        )
                        || ' m crossed the configured '
                        || l_threshold_label
                        || ' threshold of '
                        || TO_CHAR(
                            l_threshold_value,
                            'FM999999990D0000',
                            'NLS_NUMERIC_CHARACTERS=''.,'''
                        )
                        || ' m.',
                        'OPEN'
                    );
                EXCEPTION
                    WHEN DUP_VAL_ON_INDEX THEN
                        SELECT COUNT(*)
                        INTO l_open_alerts
                        FROM RISK_ALERTS
                        WHERE station_id = :NEW.station_id
                          AND alert_type = l_alert_type
                          AND alert_status IN ('OPEN', 'ACKNOWLEDGED');

                        IF l_open_alerts = 0 THEN
                            RAISE;
                        END IF;
                END;
            END IF;
        END IF;
    END IF;
END;
/

CREATE OR REPLACE TRIGGER TRG_FORECAST_ALERTS
AFTER INSERT ON FORECASTS
FOR EACH ROW
DECLARE
    l_station_id FORECAST_RUNS.station_id%TYPE;
    l_threshold WATER_LEVEL_THRESHOLDS%ROWTYPE;
    l_has_threshold BOOLEAN := TRUE;
    l_alert_type RISK_ALERTS.alert_type%TYPE;
    l_severity RISK_ALERTS.severity%TYPE;
    l_threshold_value NUMBER;
    l_threshold_label VARCHAR2(50);
    l_active_alerts NUMBER;
BEGIN
    SELECT station_id
    INTO l_station_id
    FROM FORECAST_RUNS
    WHERE run_id = :NEW.run_id;

    BEGIN
        SELECT *
        INTO l_threshold
        FROM WATER_LEVEL_THRESHOLDS
        WHERE station_id = l_station_id
          AND is_active = 'Y';
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            l_has_threshold := FALSE;
    END;

    IF l_has_threshold THEN
        IF :NEW.predicted_level_m <= l_threshold.low_critical_m THEN
            l_alert_type := 'LOW_WATER_LEVEL';
            l_severity := 'CRITICAL';
            l_threshold_value := l_threshold.low_critical_m;
            l_threshold_label := 'low critical';
        ELSIF :NEW.predicted_level_m <= l_threshold.low_warning_m THEN
            l_alert_type := 'LOW_WATER_LEVEL';
            l_severity := 'HIGH';
            l_threshold_value := l_threshold.low_warning_m;
            l_threshold_label := 'low warning';
        ELSIF :NEW.predicted_level_m >= l_threshold.high_critical_m THEN
            l_alert_type := 'HIGH_WATER_LEVEL';
            l_severity := 'CRITICAL';
            l_threshold_value := l_threshold.high_critical_m;
            l_threshold_label := 'high critical';
        ELSIF :NEW.predicted_level_m >= l_threshold.high_warning_m THEN
            l_alert_type := 'HIGH_WATER_LEVEL';
            l_severity := 'HIGH';
            l_threshold_value := l_threshold.high_warning_m;
            l_threshold_label := 'high warning';
        END IF;

        IF l_alert_type IS NOT NULL THEN
            SELECT COUNT(*)
            INTO l_active_alerts
            FROM RISK_ALERTS
            WHERE station_id = l_station_id
              AND alert_type = l_alert_type
              AND alert_status IN ('OPEN', 'ACKNOWLEDGED');

            IF l_active_alerts = 0 THEN
                BEGIN
                    INSERT INTO RISK_ALERTS (
                        station_id,
                        forecast_id,
                        alert_type,
                        severity,
                        alert_message,
                        alert_status
                    )
                    VALUES (
                        l_station_id,
                        :NEW.forecast_id,
                        l_alert_type,
                        l_severity,
                        'Forecast level '
                        || TO_CHAR(
                            :NEW.predicted_level_m,
                            'FM999999990D0000',
                            'NLS_NUMERIC_CHARACTERS=''.,'''
                        )
                        || ' m crossed the configured '
                        || l_threshold_label
                        || ' threshold of '
                        || TO_CHAR(
                            l_threshold_value,
                            'FM999999990D0000',
                            'NLS_NUMERIC_CHARACTERS=''.,'''
                        )
                        || ' m.',
                        'OPEN'
                    );
                EXCEPTION
                    WHEN DUP_VAL_ON_INDEX THEN
                        SELECT COUNT(*)
                        INTO l_active_alerts
                        FROM RISK_ALERTS
                        WHERE station_id = l_station_id
                          AND alert_type = l_alert_type
                          AND alert_status IN ('OPEN', 'ACKNOWLEDGED');

                        IF l_active_alerts = 0 THEN
                            RAISE;
                        END IF;
                END;
            END IF;
        END IF;
    END IF;
END;
/

CREATE OR REPLACE TRIGGER TRG_ALERT_RESOLUTION
BEFORE UPDATE OF alert_status ON RISK_ALERTS
FOR EACH ROW
WHEN (OLD.alert_status <> NEW.alert_status)
BEGIN
    PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

    IF :NEW.alert_status = 'RESOLVED' THEN
        :NEW.resolved_by_user_id := PKG_SECURITY.current_user_id;
        :NEW.resolved_at := SYSTIMESTAMP;
    ELSE
        :NEW.resolved_by_user_id := NULL;
        :NEW.resolved_at := NULL;
    END IF;
END;
/

CREATE OR REPLACE TRIGGER TRG_ALERT_STATUS_AUDIT
AFTER UPDATE OF alert_status ON RISK_ALERTS
FOR EACH ROW
WHEN (OLD.alert_status <> NEW.alert_status)
BEGIN
    PKG_SECURITY.write_audit(
        'UPDATE',
        'RISK_ALERTS',
        TO_CHAR(:NEW.alert_id),
        'status=' || :OLD.alert_status
            || '; resolved_by_user_id=' || :OLD.resolved_by_user_id
            || '; resolved_at='
            || TO_CHAR(:OLD.resolved_at, 'YYYY-MM-DD"T"HH24:MI:SS'),
        'status=' || :NEW.alert_status
            || '; resolved_by_user_id=' || :NEW.resolved_by_user_id
            || '; resolved_at='
            || TO_CHAR(:NEW.resolved_at, 'YYYY-MM-DD"T"HH24:MI:SS'),
        'Risk alert status changed.'
    );
END;
/
