-- Run only after the package and package body are VALID.
SET VERIFY OFF
SET SERVEROUTPUT ON
ACCEPT first_stage_id NUMBER PROMPT 'First stage ID from the staging command: '
ACCEPT last_stage_id NUMBER PROMPT 'Last stage ID from the staging command: '

BEGIN
    sl_dob_import.process_batch(&first_stage_id, &last_stage_id);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Batch committed. Run 06_verify_dob_batch.sql for totals.');
END;
/

UNDEFINE first_stage_id
UNDEFINE last_stage_id
