-- Phase 4: triggers (run as CROPINS with F5, once)
-- 1 trg_claim_audit    : audit history (old/new values) of every change to CLAIM
-- 2 trg_claim_lock     : approved claims cannot be edited or deleted (rule 5)
-- 3 trg_term_freeze    : product terms cannot change once the season has started (rule 6)
-- 4 trg_claim_payout   : fills in / checks the payout against calc_payout (rule 4)
-- 5 trg_claim_notify   : alerts into NOTIFICATION when a claim is created or decided
-- 6 trg_term_audit     : audit history of changes to PRODUCT_TERM

CREATE OR REPLACE TRIGGER trg_claim_audit
AFTER INSERT OR UPDATE OR DELETE ON claim
FOR EACH ROW
DECLARE
  v_action audit_log.action%TYPE;
  v_id     NUMBER;
  v_old    VARCHAR2(1000);
  v_new    VARCHAR2(1000);
BEGIN
  IF INSERTING THEN
    v_action := 'INSERT'; v_id := :NEW.claim_id;
    v_new := 'status=' || :NEW.status || '; payout=' || :NEW.payout_amount;
  ELSIF UPDATING THEN
    v_action := 'UPDATE'; v_id := :NEW.claim_id;
    v_old := 'status=' || :OLD.status || '; payout=' || :OLD.payout_amount;
    v_new := 'status=' || :NEW.status || '; payout=' || :NEW.payout_amount
             || '; reason=' || SUBSTR(:NEW.decision_reason, 1, 200);
  ELSE
    v_action := 'DELETE'; v_id := :OLD.claim_id;
    v_old := 'status=' || :OLD.status || '; payout=' || :OLD.payout_amount;
  END IF;
  INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by)
  VALUES ('CLAIM', v_id, v_action, v_old, v_new, SYS_CONTEXT('USERENV','SESSION_USER'));
END trg_claim_audit;
/

CREATE OR REPLACE TRIGGER trg_claim_lock
BEFORE UPDATE OR DELETE ON claim
FOR EACH ROW
BEGIN
  IF :OLD.status = 'APPROVED' THEN
    RAISE_APPLICATION_ERROR(-20401,
      'Claim ' || :OLD.claim_id || ' is APPROVED: an approved payout cannot be changed or deleted.');
  END IF;
END trg_claim_lock;
/

CREATE OR REPLACE TRIGGER trg_term_freeze
BEFORE UPDATE OR DELETE ON product_term
FOR EACH ROW
DECLARE
  v_start DATE;
BEGIN
  SELECT start_date INTO v_start FROM season WHERE season_id = :OLD.season_id;
  IF v_start <= TRUNC(SYSDATE) THEN
    RAISE_APPLICATION_ERROR(-20402,
      'Terms are locked: the season started on ' || TO_CHAR(v_start, 'YYYY-MM-DD') || '.');
  END IF;
END trg_term_freeze;
/

CREATE OR REPLACE TRIGGER trg_claim_payout
BEFORE INSERT OR UPDATE OF payout_amount ON claim
FOR EACH ROW
DECLARE
  v_max NUMBER;
BEGIN
  v_max := calc_payout(:NEW.sum_insured, :NEW.trigger_mm, :NEW.exit_mm, :NEW.season_rainfall_mm, 100);
  IF :NEW.payout_amount IS NULL THEN
    :NEW.payout_amount := v_max;                    -- fill in
  ELSIF :NEW.payout_amount > v_max + 0.01 THEN      -- check
    RAISE_APPLICATION_ERROR(-20403,
      'Payout ' || :NEW.payout_amount || ' is higher than the formula allows (' || v_max || ').');
  END IF;
END trg_claim_payout;
/

CREATE OR REPLACE TRIGGER trg_claim_notify
AFTER INSERT OR UPDATE OF status ON claim
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    INSERT INTO notification (user_id, message)
    SELECT u.user_id, 'New claim ' || :NEW.claim_id || ' needs a decision.'
      FROM user_account u JOIN role r ON r.role_id = u.role_id
     WHERE r.role_name = 'CLAIMS_OFFICER' AND u.is_active = 'Y';
  ELSIF :NEW.status <> :OLD.status THEN
    INSERT INTO notification (user_id, message)
    SELECT u.user_id, 'Your claim ' || :NEW.claim_id || ' was ' || :NEW.status || '.'
      FROM user_account u JOIN policy p ON p.farmer_id = u.farmer_id
     WHERE p.policy_id = :NEW.policy_id;
  END IF;
END trg_claim_notify;
/

CREATE OR REPLACE TRIGGER trg_term_audit
AFTER UPDATE ON product_term
FOR EACH ROW
BEGIN
  INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by)
  VALUES ('PRODUCT_TERM', :OLD.term_id, 'UPDATE',
          'trigger=' || :OLD.trigger_mm || '; exit=' || :OLD.exit_mm || '; max=' || :OLD.max_sum_insured,
          'trigger=' || :NEW.trigger_mm || '; exit=' || :NEW.exit_mm || '; max=' || :NEW.max_sum_insured,
          SYS_CONTEXT('USERENV','SESSION_USER'));
END trg_term_audit;
/

SHOW ERRORS
SELECT trigger_name, status FROM user_triggers ORDER BY trigger_name;
