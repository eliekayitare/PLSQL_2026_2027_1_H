DECLARE v_c NUMBER;
BEGIN
  SELECT MIN(claim_id) INTO v_c FROM claim WHERE status = 'PENDING';
  claims_pkg.decide_claim('officer1', v_c, 'REJECTED', 'Demo: rainfall data reviewed');
END;
/
COMMIT;

SELECT table_name, action, old_value, new_value FROM audit_log WHERE table_name = 'CLAIM' AND action = 'UPDATE';
SELECT user_id, message FROM notification;