-- Each trigger performs an automatic workflow action, independently of audit logging.
CREATE OR REPLACE TRIGGER sl_case_owner_deadline_trg
BEFORE UPDATE OF status ON sl_cases
FOR EACH ROW
BEGIN
    IF :NEW.status <> :OLD.status
       AND :NEW.status IN ('AWAITING_OWNER', 'CORRECTION_REQUIRED') THEN
        :NEW.response_deadline := CAST(SYSTIMESTAMP AS TIMESTAMP) + INTERVAL '14' DAY;
    END IF;
END;
/
SHOW ERRORS TRIGGER sl_case_owner_deadline_trg

CREATE OR REPLACE TRIGGER sl_case_close_stamp_trg
BEFORE UPDATE OF status ON sl_cases
FOR EACH ROW
BEGIN
    IF :NEW.status <> :OLD.status AND :NEW.status IN ('RESOLVED', 'WITHDRAWN') THEN
        :NEW.closed_at := CAST(SYSTIMESTAMP AS TIMESTAMP);
    END IF;
END;
/
SHOW ERRORS TRIGGER sl_case_close_stamp_trg

CREATE OR REPLACE TRIGGER sl_case_end_assignments_trg
AFTER UPDATE OF status ON sl_cases
FOR EACH ROW
BEGIN
    IF :NEW.status <> :OLD.status AND :NEW.status IN ('RESOLVED', 'WITHDRAWN') THEN
        UPDATE sl_assignments
        SET ended_at = :NEW.closed_at
        WHERE case_id = :NEW.case_id AND ended_at IS NULL;
    END IF;
END;
/
SHOW ERRORS TRIGGER sl_case_end_assignments_trg

CREATE OR REPLACE TRIGGER sl_correction_timestamps_trg
BEFORE INSERT OR UPDATE OF action_status ON sl_corrective_actions
FOR EACH ROW
BEGIN
    IF INSERTING OR :NEW.action_status <> :OLD.action_status THEN
        IF :NEW.action_status = 'REPORTED' THEN
            :NEW.reported_at := CAST(SYSTIMESTAMP AS TIMESTAMP);
        ELSIF :NEW.action_status IN ('VERIFIED', 'REJECTED') THEN
            :NEW.verified_at := CAST(SYSTIMESTAMP AS TIMESTAMP);
        END IF;
    END IF;
END;
/
SHOW ERRORS TRIGGER sl_correction_timestamps_trg
