-- Assignment 4 | Phase 4 | Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON

PROMPT === REGISTRATION DAY: PRE-TEST COUNTS ===
SELECT COUNT(*) AS enrollments_before FROM enrollments;
SELECT COUNT(*) AS log_rows_before FROM registrar_log;

DECLARE
  v_message VARCHAR2(300);
  v_enrollment_id enrollments.enrollment_id%TYPE;
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
  v_initial_log NUMBER;
  v_log_cutoff NUMBER;
  v_current_log NUMBER;
BEGIN
  SELECT COUNT(*), NVL(MAX(log_id),0)
    INTO v_initial_log, v_log_cutoff FROM registrar_log;
  -- Step 1: temporary test conditions.
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses SET max_students = 3 WHERE course_id = 115;
  DBMS_OUTPUT.PUT_LINE('Step 1: test conditions applied');

  -- Step 2: seven enrollment requests processed by cursor FOR loop.
  DBMS_OUTPUT.PUT_LINE('Step 2: enrollment requests');
  FOR request_rec IN (
    SELECT 1 AS test_no,1010 AS student_id,103 AS course_id FROM dual UNION ALL
    SELECT 2,1001,101 FROM dual UNION ALL
    SELECT 3,1016,110 FROM dual UNION ALL
    SELECT 4,1049,104 FROM dual UNION ALL
    SELECT 5,1020,115 FROM dual UNION ALL
    SELECT 6,9999,101 FROM dual UNION ALL
    SELECT 7,1030,999 FROM dual
    ORDER BY 1
  ) LOOP
    pr_enroll_student(request_rec.student_id,request_rec.course_id,v_message);
    DBMS_OUTPUT.PUT_LINE('T' || request_rec.test_no || ': ' || v_message);
  END LOOP;

  -- Step 3: four score attempts, including invalid cases.
  DBMS_OUTPUT.PUT_LINE('Step 3: scores');
  SELECT enrollment_id INTO v_enrollment_id FROM enrollments
  WHERE student_id = 1010 AND course_id = 103;
  pr_record_score(v_enrollment_id,87.3,v_message);
  DBMS_OUTPUT.PUT_LINE('T8: ' || v_message);
  pr_record_score(3,91.2,v_message);
  DBMS_OUTPUT.PUT_LINE('T9: ' || v_message);
  pr_record_score(5,105,v_message);
  DBMS_OUTPUT.PUT_LINE('T10: ' || v_message);
  pr_record_score(9999,80,v_message);
  DBMS_OUTPUT.PUT_LINE('T11: ' || v_message);

  -- Step 4: update and print GPAs.
  DBMS_OUTPUT.PUT_LINE('Step 4: GPA recalculation');
  pr_recalculate_gpa(1001,v_old,v_new);
  DBMS_OUTPUT.PUT_LINE('T12: Student 1001 GPA: ' || v_old || ' -> ' || v_new);
  pr_recalculate_gpa(1010,v_old,v_new);
  DBMS_OUTPUT.PUT_LINE('T13: Student 1010 GPA: ' || v_old || ' -> ' || v_new);

  -- Step 5: course report.
  DBMS_OUTPUT.PUT_LINE('Step 5: Computer Science report');
  pr_course_report('Computer Science');

  -- Step 6: verify this run's log actions.
  DBMS_OUTPUT.PUT_LINE('Step 6: log action counts for this run');
  FOR log_rec IN (
    SELECT action,COUNT(*) AS total FROM registrar_log
    WHERE log_id > v_log_cutoff
    GROUP BY action ORDER BY action
  ) LOOP
    -- A freshly installed lab should have an empty log before this run.
    DBMS_OUTPUT.PUT_LINE(log_rec.action || ': ' || log_rec.total);
  END LOOP;
  SELECT COUNT(*) INTO v_current_log FROM registrar_log;
  DBMS_OUTPUT.PUT_LINE('Log rows added (expected 13): ' ||
    (v_current_log - v_initial_log));
  -- Step 7: rollback the caller's transaction, not inside a stored object.
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Step 7: test transaction rolled back');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Test failed; rolled back: ' || SQLERRM);
  RAISE;
END;
/

PROMPT === STEP 6: OBJECT STATUS (VALID REQUIRED) ===
SELECT object_name,object_type,status FROM user_objects
WHERE object_name IN (
 'FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT',
 'FN_STUDENT_AVERAGE','FN_CAN_ENROLL','PR_LOG_ACTION',
 'PR_ROUND_SCORE','PR_ENROLL_STUDENT','PR_RECORD_SCORE',
 'PR_RECALCULATE_GPA','PR_RECALCULATE_ALL_GPAS','PR_COURSE_REPORT')
ORDER BY object_type,object_name;

PROMPT === STEP 7: COUNTS AFTER ROLLBACK ===
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_after_rollback FROM registrar_log;
