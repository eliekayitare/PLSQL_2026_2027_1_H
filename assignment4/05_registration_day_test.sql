-- O5_registration_day_test.sql (Phase 4)

-- ============================================================
-- (Phase 4)
-- Author : [Chrissie] | ID: [20251SEN068]
-- ============================================================
-- I wrote this script to simulate a busy registration day and test the whole
-- module in a single transaction. Nothing is committed: every change is undone
-- by the ROLLBACK in Step 7, so the script can be run again and again with the
-- same results. I do not use CREATE, DROP or COMMIT anywhere in it, because they
-- would save the changes and break the rollback.

SET SERVEROUTPUT ON
ROLLBACK;
SELECT COUNT(*) AS enrollments_before FROM enrollments;
SELECT COUNT(*) AS log_rows_before    FROM registrar_log;

-- Step 1: test conditions. I suspend student 1049 and limit course 115 to 3
-- seats, so the rules for a non-active student and a full course can be tested.

UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses SET max_students = 3 WHERE course_id = 115;

SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;

-- Step 2: enrollment requests. The seven requests come from a query with UNION
-- ALL, and a cursor FOR loop takes them one by one. For each row I call
-- pr_enroll_student and print the message it returns (T1 to T7).
DECLARE
v_msg VARCHAR2(200);
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Step 2: enrollment requests ---');
FOR r IN (SELECT 1010 AS student_id, 103 AS course_id FROM dual
UNION ALL SELECT 1001, 101 FROM dual
UNION ALL SELECT 1016, 110 FROM dual
UNION ALL SELECT 1049, 104 FROM dual
UNION ALL SELECT 1020, 115 FROM dual
UNION ALL SELECT 9999, 101 FROM dual
UNION ALL SELECT 1030, 999 FROM dual) LOOP
pr_enroll_student(r.student_id, r.course_id, v_msg);
DBMS_OUTPUT.PUT_LINE(r.student_id || ' -> ' || r.course_id || ': ' || v_msg);
END LOOP;
END;
/

-- Step 3: scores. I find the enrollment ID of student 1010 in course 103 with
-- SQL, because its number comes from a sequence and I cannot type it. Then I
-- call pr_record_score four times (T8 to T11): a valid score that needs
-- rounding, a valid score on enrollment 3, a score above 100 and an enrollment
-- ID that does not exist.
DECLARE
v_msg VARCHAR2(200);
v_enr_id enrollments.enrollment_id%TYPE;
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Step 3: scores ---');
SELECT enrollment_id INTO v_enr_id
FROM enrollments
WHERE student_id = 1010 AND course_id = 103;
pr_record_score(v_enr_id, 87.3, v_msg);  DBMS_OUTPUT.PUT_LINE('T8 : ' || v_msg);
pr_record_score(3,        91.2, v_msg);  DBMS_OUTPUT.PUT_LINE('T9 : ' || v_msg);
pr_record_score(5,        105,  v_msg);  DBMS_OUTPUT.PUT_LINE('T10: ' || v_msg);
pr_record_score(9999,     80,   v_msg);  DBMS_OUTPUT.PUT_LINE('T11: ' || v_msg);
END;
/

-- Check for T10: enrollment 5 must still have its original score and grade,
-- because the score of 105 was rejected and nothing was updated.
SELECT enrollment_id, score, grade
FROM   enrollments
WHERE  enrollment_id = 5;

-- Step 4: GPA. I recalculate the GPA of students 1001 and 1010 with
-- pr_recalculate_gpa and print the old and new values (T12 and T13). This comes
-- after Step 3, because the new scores are what change their averages.
DECLARE
v_old students.gpa%TYPE;
v_new students.gpa%TYPE;
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA ---');
pr_recalculate_gpa(1001, v_old, v_new);
DBMS_OUTPUT.PUT_LINE('T12: 1001: ' || v_old || ' -> ' || v_new);
pr_recalculate_gpa(1010, v_old, v_new);
DBMS_OUTPUT.PUT_LINE('T13: 1010: ' || v_old || ' -> ' || v_new);
END;
/

-- Step 5: report. I call pr_course_report for Computer Science, so the report
-- includes the new enrollment and the scores recorded in this transaction.
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Step 5: report ---');
pr_course_report('Computer Science');
END;
/

-- Step 6: verification. The first query counts the log rows per action for this
-- run (T14). The log was empty at the start, so all rows belong to this test.
-- The second query checks that my functions and procedures (names starting with
-- FN_ or PR_) are all VALID.
SELECT action, COUNT(*) AS rows_logged
FROM   registrar_log
GROUP BY action
ORDER BY action;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
AND (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
ORDER BY object_type, object_name;

-- Step 7: clean up. ROLLBACK undoes everything done in Steps 1 to 4. The two
-- queries after it prove that ENROLLMENTS is back to 75 rows (T15) and that the log
-- has no rows from the test
ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_after_rollback    FROM registrar_log;
