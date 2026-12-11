-- =====================================================================
-- 05_food_safety_pkg.sql  -- one procedure per user action (Option B)
-- Every procedure first checks: user exists, is ACTIVE, has the right ROLE.
-- Run as FOOD_ADMIN.
-- =====================================================================

CREATE OR REPLACE PACKAGE food_safety_pkg AS
  e_user_not_found  EXCEPTION;
  e_user_inactive   EXCEPTION;
  e_not_allowed     EXCEPTION;
  e_note_required   EXCEPTION;
  e_invalid_value   EXCEPTION;
  e_not_found       EXCEPTION;

  PROCEDURE search_product (p_user IN VARCHAR2, p_barcode IN VARCHAR2);
  PROCEDURE close_alert    (p_user IN VARCHAR2, p_alert_id IN NUMBER, p_note IN VARCHAR2);
  PROCEDURE change_limit   (p_user IN VARCHAR2, p_nutrient IN VARCHAR2, p_value IN NUMBER);
  PROCEDURE set_user_active(p_admin IN VARCHAR2, p_username IN VARCHAR2, p_active IN CHAR);
  PROCEDURE add_watchlist  (p_user IN VARCHAR2, p_barcode IN VARCHAR2);
  PROCEDURE my_watchlist   (p_user IN VARCHAR2);
  PROCEDURE advice         (p_user IN VARCHAR2, p_barcode IN VARCHAR2);
END food_safety_pkg;
/

CREATE OR REPLACE PACKAGE BODY food_safety_pkg AS

  FUNCTION check_user (p_username IN VARCHAR2, p_role1 IN VARCHAR2,
                       p_role2 IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
    v_id users.user_id%TYPE; v_active users.is_active%TYPE; v_role roles.role_name%TYPE;
  BEGIN
    BEGIN
      SELECT u.user_id, u.is_active, r.role_name INTO v_id, v_active, v_role
      FROM users u JOIN roles r ON r.role_id = u.role_id
      WHERE u.username = p_username;
    EXCEPTION WHEN NO_DATA_FOUND THEN RAISE e_user_not_found;
    END;
    IF v_active <> 'Y' THEN RAISE e_user_inactive; END IF;
    IF v_role NOT IN (p_role1, NVL(p_role2, p_role1)) THEN RAISE e_not_allowed; END IF;
    RETURN v_id;
  END check_user;

  PROCEDURE log_action(p_uid NUMBER, p_action VARCHAR2, p_details VARCHAR2) IS
  BEGIN
    INSERT INTO audit_log (user_id, action, details) VALUES (p_uid, p_action, p_details);
  END log_action;

  PROCEDURE show_error(p_code NUMBER) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('ERROR: ' || CASE p_code
      WHEN -20001 THEN 'User not found.'
      WHEN -20002 THEN 'Your account is inactive. No action is allowed.'
      WHEN -20003 THEN 'Your role is not allowed to do this action.'
      WHEN -20004 THEN 'A closing note is required to close an alert.'
      WHEN -20005 THEN 'Value must be between 0 and 100.'
      WHEN -20006 THEN 'Record not found.'
      ELSE 'Unexpected error.' END);
  END show_error;

  PROCEDURE search_product (p_user IN VARCHAR2, p_barcode IN VARCHAR2) IS
    v_uid NUMBER;
  BEGIN
    v_uid := check_user(p_user, 'CONSUMER', 'INSPECTOR');
    FOR r IN (SELECT p.product_name, b.brand_name, n.energy_kcal, n.sugar_g,
                     n.salt_g, n.fat_g, n.grade
              FROM products p
              LEFT JOIN brands b ON b.brand_id = p.brand_id
              JOIN nutrition_values n ON n.product_id = p.product_id
              WHERE p.barcode = p_barcode) LOOP
      DBMS_OUTPUT.PUT_LINE(r.product_name || ' (' || NVL(r.brand_name,'Unknown brand') || ')');
      DBMS_OUTPUT.PUT_LINE('Energy ' || r.energy_kcal || ' kcal | Sugar ' || r.sugar_g
        || ' g | Salt ' || r.salt_g || ' g | Fat ' || r.fat_g || ' g | Nutri-Score '
        || NVL(r.grade,'n/a'));
      log_action(v_uid, 'SEARCH', p_barcode);
      COMMIT;
      RETURN;
    END LOOP;
    RAISE e_not_found;
  EXCEPTION
    WHEN e_user_not_found THEN show_error(-20001);
    WHEN e_user_inactive  THEN show_error(-20002);
    WHEN e_not_allowed    THEN show_error(-20003);
    WHEN e_not_found      THEN show_error(-20006);
  END search_product;

  PROCEDURE close_alert (p_user IN VARCHAR2, p_alert_id IN NUMBER, p_note IN VARCHAR2) IS
    v_uid NUMBER; v_cnt NUMBER;
  BEGIN
    v_uid := check_user(p_user, 'INSPECTOR');
    IF p_note IS NULL OR TRIM(p_note) IS NULL THEN
      RAISE e_note_required;
    END IF;
    UPDATE alerts SET status = 'CLOSED', closed_by = v_uid, closing_note = p_note
    WHERE alert_id = p_alert_id AND status = 'OPEN';
    v_cnt := SQL%ROWCOUNT;
    IF v_cnt = 0 THEN
      RAISE e_not_found;
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alert ' || p_alert_id || ' closed.');
  EXCEPTION
    WHEN e_user_not_found  THEN show_error(-20001);
    WHEN e_user_inactive   THEN show_error(-20002);
    WHEN e_not_allowed     THEN show_error(-20003);
    WHEN e_note_required   THEN show_error(-20004);
    WHEN e_not_found       THEN ROLLBACK; show_error(-20006);
  END close_alert;

  PROCEDURE change_limit (p_user IN VARCHAR2, p_nutrient IN VARCHAR2, p_value IN NUMBER) IS
    v_uid NUMBER;
  BEGIN
    v_uid := check_user(p_user, 'NUTRITIONIST');
    IF p_value IS NULL OR p_value NOT BETWEEN 0 AND 100 THEN
      RAISE e_invalid_value;
    END IF;
    UPDATE nutrient_limits SET max_g_per_100g = p_value, updated_by = v_uid
    WHERE nutrient_code = UPPER(p_nutrient);
    IF SQL%ROWCOUNT = 0 THEN
      RAISE e_not_found;
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Limit for ' || UPPER(p_nutrient) || ' set to ' || p_value);
  EXCEPTION
    WHEN e_user_not_found THEN show_error(-20001);
    WHEN e_user_inactive  THEN show_error(-20002);
    WHEN e_not_allowed    THEN show_error(-20003);
    WHEN e_invalid_value  THEN show_error(-20005);
    WHEN e_not_found      THEN ROLLBACK; show_error(-20006);
  END change_limit;

  PROCEDURE set_user_active (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_active IN CHAR) IS
    v_uid NUMBER;
  BEGIN
    v_uid := check_user(p_admin, 'ADMIN');
    UPDATE users SET is_active = p_active WHERE username = p_username;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE e_not_found;
    END IF;
    log_action(v_uid, 'USER_ACTIVE_' || p_active, p_username);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || p_username || ' active = ' || p_active);
  EXCEPTION
    WHEN e_user_not_found THEN show_error(-20001);
    WHEN e_user_inactive  THEN show_error(-20002);
    WHEN e_not_allowed    THEN show_error(-20003);
    WHEN e_not_found      THEN ROLLBACK; show_error(-20006);
  END set_user_active;

  PROCEDURE add_watchlist (p_user IN VARCHAR2, p_barcode IN VARCHAR2) IS
    v_uid NUMBER; v_pid NUMBER;
  BEGIN
    v_uid := check_user(p_user, 'CONSUMER');
    BEGIN
      SELECT product_id INTO v_pid FROM products WHERE barcode = p_barcode;
    EXCEPTION WHEN NO_DATA_FOUND THEN RAISE e_not_found;
    END;
    INSERT INTO watchlist (user_id, product_id) VALUES (v_uid, v_pid);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Added to your watchlist.');
  EXCEPTION
    WHEN e_user_not_found THEN show_error(-20001);
    WHEN e_user_inactive  THEN show_error(-20002);
    WHEN e_not_allowed    THEN show_error(-20003);
    WHEN e_not_found      THEN show_error(-20006);
    WHEN DUP_VAL_ON_INDEX THEN DBMS_OUTPUT.PUT_LINE('Already on your watchlist.');
  END add_watchlist;

  -- Question 6: watchlist products that have open alerts
  PROCEDURE my_watchlist (p_user IN VARCHAR2) IS
    v_uid NUMBER; v_any BOOLEAN := FALSE;
  BEGIN
    v_uid := check_user(p_user, 'CONSUMER');
    FOR r IN (SELECT p.product_name, p.barcode,
                     (SELECT COUNT(*) FROM alerts a
                      WHERE a.product_id = p.product_id AND a.status = 'OPEN') AS open_alerts
              FROM watchlist w JOIN products p ON p.product_id = w.product_id
              WHERE w.user_id = v_uid) LOOP
      v_any := TRUE;
      DBMS_OUTPUT.PUT_LINE(r.product_name || ' [' || r.barcode || '] open alerts: ' || r.open_alerts);
    END LOOP;
    IF NOT v_any THEN
      DBMS_OUTPUT.PUT_LINE('Your watchlist is empty.');
    END IF;
  EXCEPTION
    WHEN e_user_not_found THEN show_error(-20001);
    WHEN e_user_inactive  THEN show_error(-20002);
    WHEN e_not_allowed    THEN show_error(-20003);
  END my_watchlist;

  -- Innovation: weekly advice based on the user's health profile
  PROCEDURE advice (p_user IN VARCHAR2, p_barcode IN VARCHAR2) IS
    v_uid NUMBER; v_prof users.health_profile%TYPE;
    v_sugar NUMBER; v_salt NUMBER; v_sl NUMBER; v_tl NUMBER; v_over NUMBER := 0;
  BEGIN
    v_uid := check_user(p_user, 'CONSUMER');
    SELECT health_profile INTO v_prof FROM users WHERE user_id = v_uid;
    SELECT sugar_limit_g, salt_limit_g INTO v_sl, v_tl
    FROM health_profiles WHERE profile_code = v_prof;
    BEGIN
      SELECT n.sugar_g, n.salt_g INTO v_sugar, v_salt
      FROM products p JOIN nutrition_values n ON n.product_id = p.product_id
      WHERE p.barcode = p_barcode;
    EXCEPTION WHEN NO_DATA_FOUND THEN RAISE e_not_found;
    END;
    IF v_sugar > v_sl THEN v_over := v_over + 1; END IF;
    IF v_salt  > v_tl THEN v_over := v_over + 1; END IF;
    DBMS_OUTPUT.PUT_LINE('Profile: ' || v_prof);
    DBMS_OUTPUT.PUT_LINE(CASE v_over
      WHEN 0 THEN 'Within your limits: fine to eat regularly.'
      WHEN 1 THEN 'One nutrient is high for your profile: at most 3 times a week.'
      ELSE 'Sugar and salt are both high for your profile: at most once a week.' END);
    log_action(v_uid, 'ADVICE', p_barcode);
    COMMIT;
  EXCEPTION
    WHEN e_user_not_found THEN show_error(-20001);
    WHEN e_user_inactive  THEN show_error(-20002);
    WHEN e_not_allowed    THEN show_error(-20003);
    WHEN e_not_found      THEN show_error(-20006);
  END advice;

END food_safety_pkg;
/