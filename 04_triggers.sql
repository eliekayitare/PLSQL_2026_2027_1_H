-- =====================================================================
-- 04_triggers.sql  -- the 4 automatic actions. Run as FOOD_ADMIN.
-- =====================================================================

-- 1. Rule 2: a nutrient above the nutritionist's limit creates an alert
CREATE OR REPLACE TRIGGER trg_nutrition_alerts
AFTER INSERT OR UPDATE OF sugar_g, salt_g, fat_g ON nutrition_values
FOR EACH ROW
DECLARE
  v_val  NUMBER;
  v_open NUMBER;
BEGIN
  FOR r IN (SELECT nutrient_code, max_g_per_100g FROM nutrient_limits) LOOP
    v_val := CASE r.nutrient_code WHEN 'SUGAR' THEN :NEW.sugar_g
                                  WHEN 'SALT'  THEN :NEW.salt_g
                                  ELSE :NEW.fat_g END;
    IF v_val > r.max_g_per_100g THEN
      SELECT COUNT(*) INTO v_open FROM alerts
      WHERE product_id = :NEW.product_id AND alert_type = r.nutrient_code
        AND status = 'OPEN';
      IF v_open = 0 THEN
        INSERT INTO alerts (product_id, alert_type, message)
        VALUES (:NEW.product_id, r.nutrient_code,
                r.nutrient_code || ' is ' || v_val || ' g, above the limit of '
                || r.max_g_per_100g || ' g per 100 g');
      END IF;
    END IF;
  END LOOP;
END;
/

-- 2. Rule 3: a flagged additive creates an alert
CREATE OR REPLACE TRIGGER trg_additive_alert
AFTER INSERT ON product_additives
FOR EACH ROW
DECLARE
  v_flag additives.is_flagged%TYPE;
  v_code additives.e_code%TYPE;
BEGIN
  SELECT is_flagged, e_code INTO v_flag, v_code
  FROM additives WHERE additive_id = :NEW.additive_id;
  IF v_flag = 'Y' THEN
    INSERT INTO alerts (product_id, alert_type, message)
    VALUES (:NEW.product_id, 'ADDITIVE', 'Contains flagged additive ' || v_code);
  END IF;
END;
/

-- 3. Rule 5: every limit change is logged (who, what, when)
CREATE OR REPLACE TRIGGER trg_limit_history
BEFORE UPDATE OF max_g_per_100g ON nutrient_limits
FOR EACH ROW
BEGIN
  :NEW.updated_on := SYSDATE;
  INSERT INTO limit_history (nutrient_code, old_value, new_value, changed_by)
  VALUES (:OLD.nutrient_code, :OLD.max_g_per_100g, :NEW.max_g_per_100g, :NEW.updated_by);
  INSERT INTO audit_log (user_id, action, details)
  VALUES (:NEW.updated_by, 'LIMIT_CHANGED',
          :OLD.nutrient_code || ': ' || :OLD.max_g_per_100g || ' -> ' || :NEW.max_g_per_100g);
END;
/

-- 4. Closing an alert fills the date and writes the history
CREATE OR REPLACE TRIGGER trg_alert_closed
BEFORE UPDATE OF status ON alerts
FOR EACH ROW
WHEN (NEW.status = 'CLOSED' AND OLD.status = 'OPEN')
BEGIN
  :NEW.closed_on := SYSDATE;
  INSERT INTO audit_log (user_id, action, details)
  VALUES (:NEW.closed_by, 'ALERT_CLOSED',
          'Alert ' || :OLD.alert_id || ' closed: ' || SUBSTR(:NEW.closing_note,1,300));
END;
/