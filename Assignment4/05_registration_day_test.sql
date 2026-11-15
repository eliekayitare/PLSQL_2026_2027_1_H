-- ============================================================
-- Script 05 - Phase 4: Registration Day integration test
-- ============================================================
SET SERVEROUTPUT ON
VARIABLE v_start_log NUMBER

-- ===========================================
-- STEPS 1 to 5: conditions, enrollments, scores, GPA, report
-- Author : ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks:
--   Step 1: make student 1049 'Suspended' and set max_students of course 115 to 3.
--   Step 2: process 7 enrollment requests with a cursor FOR loop and
--           pr_enroll_student, printing each message.
--   Step 3: record the 4 scores (find the new enrollment id with SQL).
--   Step 4: recalculate the GPA of students 1001 and 1010.
--   Step 5: call pr_course_report for Computer Science.
-- My approach:
--   Before anything, I save the highest log_id in the bind variable
--   :v_start_log, so Step 6 and Step 7 can count only the log rows of THIS
--   run. For Step 2 the seven requests come from a SELECT ... FROM dual
--   UNION ALL with a number column t and ORDER BY t, so they run in the
--   order T1 to T7. The enrollment id of the new student 1010 in course 103
--   is found with a SELECT (not typed). The GPA values are printed with
--   TO_CHAR 'FM0.00' to show two decimals.
DECLARE
  v_msg    VARCHAR2(200);
  v_enr_id enrollments.enrollment_id%TYPE;
  v_old    students.gpa%TYPE;
  v_new    students.gpa%TYPE;
BEGIN
  SELECT NVL(MAX(log_id), 0) INTO :v_start_log FROM registrar_log;

  DBMS_OUTPUT.PUT_LINE('--- Step 1: test conditions ---');
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

  DBMS_OUTPUT.PUT_LINE('--- Step 2: enrollment requests ---');
  FOR r IN (SELECT 1 AS t, 1010 AS student_id, 103 AS course_id FROM dual
            UNION ALL SELECT 2, 1001, 101 FROM dual
            UNION ALL SELECT 3, 1016, 110 FROM dual
            UNION ALL SELECT 4, 1049, 104 FROM dual
            UNION ALL SELECT 5, 1020, 115 FROM dual
            UNION ALL SELECT 6, 9999, 101 FROM dual
            UNION ALL SELECT 7, 1030, 999 FROM dual
            ORDER BY 1)
  LOOP
    pr_enroll_student(r.student_id, r.course_id, v_msg);
    DBMS_OUTPUT.PUT_LINE('T' || r.t || ' (' || r.student_id || ' in ' ||
                         r.course_id || '): ' || v_msg);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('--- Step 3: scores ---');
  SELECT enrollment_id
  INTO   v_enr_id
  FROM   enrollments
  WHERE  student_id = 1010
  AND    course_id  = 103;

  pr_record_score(v_enr_id, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('T8  (87.3 for 1010 in 103): ' || v_msg);
  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('T9  (91.2 for enrollment 3): ' || v_msg);
  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('T10 (105 for enrollment 5): ' || v_msg);
  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('T11 (80 for enrollment 9999): ' || v_msg);

  DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA recalculation ---');
  pr_recalculate_gpa(1001, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('T12 student 1001: ' || TO_CHAR(v_old, 'FM0.00') ||
                       ' -> ' || TO_CHAR(v_new, 'FM0.00'));
  pr_recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('T13 student 1010: ' || TO_CHAR(v_old, 'FM0.00') ||
                       ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  DBMS_OUTPUT.PUT_LINE('--- Step 5: Computer Science report ---');
  pr_course_report('Computer Science');
END;
/

-- ===========================================
-- STEP 6: Verification (SQL recap), still BEFORE the rollback
-- Author :ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: show the number of log rows per action for this run,
-- and show that all my functions and procedures are VALID.
-- My approach: GROUP BY action on REGISTRAR_LOG, using log_id > :v_start_log
-- so only the rows of this run are counted (expected T14: ENROLL 1,
-- ENROLL_REJECTED 6, SCORE 2, SCORE_REJECTED 2, GPA_UPDATE 2). USER_OBJECTS
-- shows the status of my FN_ and PR_ objects (all should be VALID).
SELECT action, COUNT(*) AS rows_logged
FROM   registrar_log
WHERE  log_id > :v_start_log
GROUP BY action
ORDER BY action;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND   (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
ORDER BY object_type, object_name;

-- ===========================================
-- STEP 7: Clean up
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: ROLLBACK, then show with SQL that ENROLLMENTS is back
-- to 75 rows and REGISTRAR_LOG has no rows from the test.
-- My approach: ROLLBACK undoes every change of the test (enrollments,
-- scores, GPAs, the suspended student, the course capacity and the log
-- rows). Then I count again. I also show student 1049 and course 115 to
-- prove that they are back to their original values (Active / 35).
ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;           

SELECT COUNT(*) AS test_log_rows_left
FROM   registrar_log
WHERE  log_id > :v_start_log;                                               

SELECT status AS status_of_1049 FROM students WHERE student_id = 1049;     
SELECT max_students AS max_students_course_115 FROM courses WHERE course_id = 115;  

