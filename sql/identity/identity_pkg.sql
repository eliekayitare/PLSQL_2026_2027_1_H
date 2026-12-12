-- identity: the public API for accounts, residents and QR codes.

CREATE OR REPLACE PACKAGE identity_pkg AS
  ------------------------------------------------------------------ accounts
  -- Admin only. Scope: village for RESIDENT/VILLAGE_LEADER, sector or
  -- district for AREA_OFFICER, nothing for ADMIN.
  FUNCTION create_user(p_actor_id NUMBER, p_username VARCHAR2, p_full_name VARCHAR2,
                       p_role VARCHAR2, p_village_id NUMBER DEFAULT NULL,
                       p_sector_id NUMBER DEFAULT NULL, p_district_id NUMBER DEFAULT NULL)
    RETURN NUMBER;

  PROCEDURE assign_role(p_actor_id NUMBER, p_user_id NUMBER, p_role VARCHAR2,
                        p_village_id NUMBER DEFAULT NULL, p_sector_id NUMBER DEFAULT NULL,
                        p_district_id NUMBER DEFAULT NULL);

  PROCEDURE set_user_active(p_actor_id NUMBER, p_user_id NUMBER, p_active BOOLEAN);

  ----------------------------------------------------------------- residents
  -- Admin, or the leader of that village. The national ID must agree with
  -- the birth year and gender it encodes.
  FUNCTION register_resident(p_actor_id NUMBER, p_national_id VARCHAR2, p_full_name VARCHAR2,
                             p_gender VARCHAR2, p_birth_date DATE, p_village_id NUMBER)
    RETURN NUMBER;

  PROCEDURE set_resident_active(p_actor_id NUMBER, p_resident_id NUMBER, p_active BOOLEAN);

  -- Admin: ties a RESIDENT or VILLAGE_LEADER account to the person.
  PROCEDURE link_account(p_actor_id NUMBER, p_resident_id NUMBER, p_user_id NUMBER);

  ------------------------------------------------------------------ QR codes
  -- Admin or the village leader. Revokes any active code and returns the new
  -- token (the text the QR image encodes).
  FUNCTION issue_qr(p_actor_id NUMBER, p_resident_id NUMBER) RETURN VARCHAR2;

  PROCEDURE revoke_qr(p_actor_id NUMBER, p_resident_id NUMBER);

  -- Checks the national ID format and what it encodes; NULL when valid.
  FUNCTION national_id_problem(p_national_id VARCHAR2, p_gender VARCHAR2, p_birth_date DATE)
    RETURN VARCHAR2;
END identity_pkg;
/

CREATE OR REPLACE PACKAGE BODY identity_pkg AS
  PROCEDURE check_scope_args(p_role VARCHAR2, p_village_id NUMBER, p_sector_id NUMBER,
                             p_district_id NUMBER) IS
  BEGIN
    IF p_role NOT IN ('RESIDENT', 'VILLAGE_LEADER', 'AREA_OFFICER', 'ADMIN') OR p_role IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Unknown role ' || NVL(p_role, '(none)') || '.');
    ELSIF p_role IN ('RESIDENT', 'VILLAGE_LEADER')
      AND (p_village_id IS NULL OR p_sector_id IS NOT NULL OR p_district_id IS NOT NULL) THEN
      err_pkg.raise_error(err_pkg.c_bad_input, p_role || ' needs a village and nothing else.');
    ELSIF p_role = 'AREA_OFFICER'
      AND (p_village_id IS NOT NULL OR (p_sector_id IS NULL) = (p_district_id IS NULL)) THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'AREA_OFFICER needs either a sector or a district.');
    ELSIF p_role = 'ADMIN'
      AND (p_village_id IS NOT NULL OR p_sector_id IS NOT NULL OR p_district_id IS NOT NULL) THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'ADMIN has no area.');
    END IF;
  END;

  FUNCTION create_user(p_actor_id NUMBER, p_username VARCHAR2, p_full_name VARCHAR2,
                       p_role VARCHAR2, p_village_id NUMBER DEFAULT NULL,
                       p_sector_id NUMBER DEFAULT NULL, p_district_id NUMBER DEFAULT NULL)
    RETURN NUMBER IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN', 'CREATE_USER');
    v_id    NUMBER;
  BEGIN
    IF NOT REGEXP_LIKE(p_username, '^[a-z][a-z0-9._-]{2,59}$') THEN
      err_pkg.raise_error(err_pkg.c_bad_input,
        'Username must be 3-60 lower-case letters, digits, dots, dashes or underscores.');
    END IF;
    IF TRIM(p_full_name) IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Full name is required.');
    END IF;
    check_scope_args(p_role, p_village_id, p_sector_id, p_district_id);
    BEGIN
      INSERT INTO app_user (username, full_name, role, village_id, sector_id, district_id)
      VALUES (p_username, TRIM(p_full_name), p_role, p_village_id, p_sector_id, p_district_id)
      RETURNING user_id INTO v_id;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        IF p_role = 'VILLAGE_LEADER' THEN
          err_pkg.raise_error(err_pkg.c_bad_input,
            'Username ' || p_username || ' is taken, or village ' || p_village_id || ' already has an active leader.');
        END IF;
        err_pkg.raise_error(err_pkg.c_bad_input, 'Username ' || p_username || ' is taken.');
    END;
    audit_pkg.ok(v_actor.user_id, 'CREATE_USER', 'user ' || v_id, p_role);
    RETURN v_id;
  END;

  PROCEDURE assign_role(p_actor_id NUMBER, p_user_id NUMBER, p_role VARCHAR2,
                        p_village_id NUMBER DEFAULT NULL, p_sector_id NUMBER DEFAULT NULL,
                        p_district_id NUMBER DEFAULT NULL) IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN', 'ASSIGN_ROLE');
  BEGIN
    check_scope_args(p_role, p_village_id, p_sector_id, p_district_id);
    IF p_user_id = v_actor.user_id AND p_role <> 'ADMIN' THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'An admin cannot remove their own admin role.');
    END IF;
    BEGIN
      UPDATE app_user
         SET role = p_role, village_id = p_village_id, sector_id = p_sector_id, district_id = p_district_id
       WHERE user_id = p_user_id;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        err_pkg.raise_error(err_pkg.c_bad_input, 'Village ' || p_village_id || ' already has an active leader.');
    END;
    IF SQL%ROWCOUNT = 0 THEN
      err_pkg.raise_error(err_pkg.c_unknown_user, 'No account with id ' || p_user_id || '.');
    END IF;
    audit_pkg.ok(v_actor.user_id, 'ASSIGN_ROLE', 'user ' || p_user_id, p_role);
  END;

  PROCEDURE set_user_active(p_actor_id NUMBER, p_user_id NUMBER, p_active BOOLEAN) IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN', 'SET_USER_ACTIVE');
  BEGIN
    IF p_user_id = v_actor.user_id AND NOT p_active THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'An admin cannot deactivate their own account.');
    END IF;
    BEGIN
      UPDATE app_user SET is_active = CASE WHEN p_active THEN 'Y' ELSE 'N' END WHERE user_id = p_user_id;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        err_pkg.raise_error(err_pkg.c_bad_input, 'That village already has another active leader.');
    END;
    IF SQL%ROWCOUNT = 0 THEN
      err_pkg.raise_error(err_pkg.c_unknown_user, 'No account with id ' || p_user_id || '.');
    END IF;
    audit_pkg.ok(v_actor.user_id, 'SET_USER_ACTIVE', 'user ' || p_user_id,
                 CASE WHEN p_active THEN 'activated' ELSE 'deactivated' END);
  END;

  FUNCTION national_id_problem(p_national_id VARCHAR2, p_gender VARCHAR2, p_birth_date DATE)
    RETURN VARCHAR2 IS
  BEGIN
    -- Rwandan ID: 1 YYYY G NNNNNNN F CC; G is 8 for male, 7 for female.
    IF p_national_id IS NULL OR NOT REGEXP_LIKE(p_national_id, '^1[0-9]{15}$') THEN
      RETURN 'National ID must be 16 digits starting with 1.';
    ELSIF SUBSTR(p_national_id, 2, 4) <> TO_CHAR(p_birth_date, 'YYYY') THEN
      RETURN 'National ID says birth year ' || SUBSTR(p_national_id, 2, 4)
             || ' but the birth date is in ' || TO_CHAR(p_birth_date, 'YYYY') || '.';
    ELSIF SUBSTR(p_national_id, 6, 1) <> CASE p_gender WHEN 'M' THEN '8' WHEN 'F' THEN '7' END
       OR p_gender NOT IN ('M', 'F') OR p_gender IS NULL THEN
      RETURN 'National ID gender digit does not match gender ' || NVL(p_gender, '(none)') || '.';
    END IF;
    RETURN NULL;
  END;

  FUNCTION register_resident(p_actor_id NUMBER, p_national_id VARCHAR2, p_full_name VARCHAR2,
                             p_gender VARCHAR2, p_birth_date DATE, p_village_id NUMBER)
    RETURN NUMBER IS
    v_actor   sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN,VILLAGE_LEADER', 'REGISTER_RESIDENT');
    v_problem VARCHAR2(300);
    v_id      NUMBER;
    v_name    resident.full_name%TYPE := TRIM(REGEXP_REPLACE(p_full_name, '[[:space:]]+', ' '));
  BEGIN
    sec_pkg.require_village_scope(v_actor, p_village_id, 'REGISTER_RESIDENT');
    IF v_name IS NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Full name is required.');
    END IF;
    IF p_birth_date IS NULL OR p_birth_date > ADD_MONTHS(clock_pkg.today, -12 * 16) THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'Residents taking part in Umuganda must be at least 16.');
    END IF;
    v_problem := national_id_problem(p_national_id, p_gender, p_birth_date);
    IF v_problem IS NOT NULL THEN
      err_pkg.raise_error(err_pkg.c_bad_input, v_problem);
    END IF;
    BEGIN
      INSERT INTO resident (national_id, full_name, gender, birth_date, village_id, registered_on)
      VALUES (p_national_id, v_name, p_gender, TRUNC(p_birth_date), p_village_id, clock_pkg.today)
      RETURNING resident_id INTO v_id;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        err_pkg.raise_error(err_pkg.c_bad_input,
          'National ID ' || p_national_id || ' is already registered; residents cannot be entered twice.');
    END;
    audit_pkg.ok(v_actor.user_id, 'REGISTER_RESIDENT', 'resident ' || v_id);
    RETURN v_id;
  END;

  FUNCTION load_resident(p_resident_id NUMBER) RETURN resident%ROWTYPE IS
    r resident%ROWTYPE;
  BEGIN
    SELECT * INTO r FROM resident WHERE resident_id = p_resident_id;
    RETURN r;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      err_pkg.raise_error(err_pkg.c_bad_input, 'No resident with id ' || p_resident_id || '.');
  END;

  PROCEDURE set_resident_active(p_actor_id NUMBER, p_resident_id NUMBER, p_active BOOLEAN) IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN,VILLAGE_LEADER', 'SET_RESIDENT_ACTIVE');
    r       resident%ROWTYPE := load_resident(p_resident_id);
  BEGIN
    sec_pkg.require_village_scope(v_actor, r.village_id, 'SET_RESIDENT_ACTIVE');
    UPDATE resident SET is_active = CASE WHEN p_active THEN 'Y' ELSE 'N' END
     WHERE resident_id = p_resident_id;
    audit_pkg.ok(v_actor.user_id, 'SET_RESIDENT_ACTIVE', 'resident ' || p_resident_id,
                 CASE WHEN p_active THEN 'activated' ELSE 'deactivated' END);
  END;

  PROCEDURE link_account(p_actor_id NUMBER, p_resident_id NUMBER, p_user_id NUMBER) IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN', 'LINK_ACCOUNT');
    r       resident%ROWTYPE := load_resident(p_resident_id);
    u       app_user%ROWTYPE;
  BEGIN
    SELECT * INTO u FROM app_user WHERE user_id = p_user_id;
    IF u.role NOT IN ('RESIDENT', 'VILLAGE_LEADER') OR u.village_id <> r.village_id THEN
      err_pkg.raise_error(err_pkg.c_bad_input,
        'Only a resident or leader account of the same village can be linked to a resident.');
    END IF;
    BEGIN
      UPDATE resident SET user_id = p_user_id WHERE resident_id = p_resident_id;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        err_pkg.raise_error(err_pkg.c_bad_input, 'Account ' || p_user_id || ' is already linked to another resident.');
    END;
    audit_pkg.ok(v_actor.user_id, 'LINK_ACCOUNT', 'resident ' || p_resident_id, 'user ' || p_user_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      err_pkg.raise_error(err_pkg.c_unknown_user, 'No account with id ' || p_user_id || '.');
  END;

  FUNCTION issue_qr(p_actor_id NUMBER, p_resident_id NUMBER) RETURN VARCHAR2 IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN,VILLAGE_LEADER', 'ISSUE_QR');
    r       resident%ROWTYPE := load_resident(p_resident_id);
    v_token qr_code.token%TYPE;
  BEGIN
    sec_pkg.require_village_scope(v_actor, r.village_id, 'ISSUE_QR');
    IF r.is_active <> 'Y' THEN
      err_pkg.raise_error(err_pkg.c_resident_inactive,
        'Resident ' || r.full_name || ' is inactive; reactivate before issuing a QR code.');
    END IF;
    UPDATE qr_code SET status = 'REVOKED' WHERE resident_id = p_resident_id AND status = 'ACTIVE';
    v_token := 'UMG1-' || LOWER(RAWTOHEX(DBMS_CRYPTO.RANDOMBYTES(16)));
    -- expires_on is filled by qr_code_expiry_trg from QR_VALID_DAYS.
    INSERT INTO qr_code (resident_id, token, issued_on)
    VALUES (p_resident_id, v_token, clock_pkg.today);
    audit_pkg.ok(v_actor.user_id, 'ISSUE_QR', 'resident ' || p_resident_id);
    RETURN v_token;
  END;

  PROCEDURE revoke_qr(p_actor_id NUMBER, p_resident_id NUMBER) IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN,VILLAGE_LEADER', 'REVOKE_QR');
    r       resident%ROWTYPE := load_resident(p_resident_id);
  BEGIN
    sec_pkg.require_village_scope(v_actor, r.village_id, 'REVOKE_QR');
    UPDATE qr_code SET status = 'REVOKED' WHERE resident_id = p_resident_id AND status = 'ACTIVE';
    audit_pkg.ok(v_actor.user_id, 'REVOKE_QR', 'resident ' || p_resident_id);
  END;
END identity_pkg;
/
