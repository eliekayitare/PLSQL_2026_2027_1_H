-- Phase 4: trigger tests (run as CROPINS with F5, after 07a). Errors are expected where marked.
SET SERVEROUTPUT ON

PROMPT 1. Edit an APPROVED claim: expect ORA-20401
UPDATE claim SET payout_amount = 1 WHERE status = 'APPROVED';

PROMPT 2. Delete an APPROVED claim: expect ORA-20401
DELETE FROM claim WHERE status = 'APPROVED';

PROMPT 3. Change terms of a season that already started: expect ORA-20402
UPDATE product_term SET trigger_mm = trigger_mm + 1
 WHERE term_id = (SELECT MIN(t.term_id) FROM product_term t JOIN season s ON s.season_id = t.season_id
                   WHERE s.start_date < SYSDATE);

PROMPT 4. Payout above the formula: expect ORA-20403
INSERT INTO claim (policy_id, season_rainfall_mm, trigger_mm, exit_mm, sum_insured, payout_amount, status, explanation)
VALUES ((SELECT MAX(policy_id) FROM policy), 300, 400, 350, 200000, 999999, 'PENDING', 'trigger test');

PROMPT 5. NULL payout is filled in by the trigger: expect 200000
INSERT INTO claim (policy_id, season_rainfall_mm, trigger_mm, exit_mm, sum_insured, payout_amount, status, explanation)
VALUES ((SELECT MAX(policy_id) FROM policy), 300, 400, 350, 200000, NULL, 'PENDING', 'trigger test');
SELECT claim_id, payout_amount FROM claim WHERE explanation = 'trigger test';
ROLLBACK;

PROMPT 6. Terms of a FUTURE season (2027) can change: succeeds, and is audited
UPDATE product_term SET trigger_mm = trigger_mm + 1
 WHERE term_id = (SELECT MIN(t.term_id) FROM product_term t JOIN season s ON s.season_id = t.season_id
                   WHERE s.season_year = 2027);
SELECT audit_id, table_name, action, old_value, new_value FROM audit_log WHERE table_name = 'PRODUCT_TERM';
ROLLBACK;

PROMPT 7. Audit and notification evidence
SELECT table_name, action, COUNT(*) AS rows_logged FROM audit_log GROUP BY table_name, action ORDER BY 1, 2;
SELECT COUNT(*) AS notifications FROM notification;
