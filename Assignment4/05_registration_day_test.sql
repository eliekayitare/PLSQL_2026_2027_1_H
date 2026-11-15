-- =====================================================================
-- Assignment 4 - Registrar Module
-- Script  : 05_registration_day_test.sql   (Phase 4)
-- Purpose : "Registration Day" integration test. A short series of
--           blocks and queries that run in ONE session = ONE transaction
--           (nothing is committed) and end with ROLLBACK, so the script
--           can be run again and again with the same results.
--             Block 1      : steps 1 to 5 (DBMS_OUTPUT + results table T1-T13)
--             SQL queries  : step 6 (tables: log rows per action, T14,
--                            USER_OBJECTS)
--             ROLLBACK     : step 7, then SQL tables that prove the clean-up (T15)
-- Needs   : scripts 01 - 04 already executed, data as in the starter
--           script (75 enrollments, empty REGISTRAR_LOG).
-- Run     : the WHOLE file at once (F5 / Run Script), in one session.
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET AUTOCOMMIT OFF
SET LINESIZE 220
SET PAGESIZE 100

-- start time of this run, used later to find "the log rows of this run"
VARIABLE v_start VARCHAR2(14)

-- ---------------------------------------------------------------------
-- Block 1: steps 1 to 5
-- ---------------------------------------------------------------------
DECLARE
    v_message       VARCHAR2(200);
    v_enrollment_id enrollments.enrollment_id%TYPE;
    v_score_before  enrollments.score%TYPE;
    v_score_now     enrollments.score%TYPE;
    v_old_gpa       students.gpa%TYPE;
    v_new_gpa       students.gpa%TYPE;
    v_status        students.status%TYPE;
    v_max           courses.max_students%TYPE;
    v_count         NUMBER;
    v_actual        VARCHAR2(200);

    -- results of T1 - T13, printed as a table at the end of the block
    TYPE t_txt IS TABLE OF VARCHAR2(200) INDEX BY PLS_INTEGER;
    t_req t_txt;
    t_exp t_txt;
    t_act t_txt;
    t_res t_txt;

    PROCEDURE add_result (p_no  IN PLS_INTEGER, p_req IN VARCHAR2,
                          p_exp IN VARCHAR2,    p_act IN VARCHAR2,
                          p_ok  IN BOOLEAN) IS
    BEGIN
        t_req(p_no) := p_req;
        t_exp(p_no) := p_exp;
        t_act(p_no) := p_act;
        t_res(p_no) := CASE WHEN p_ok THEN 'PASS' ELSE 'CHECK' END;
    END add_result;
BEGIN
    :v_start := TO_CHAR(SYSDATE, 'YYYYMMDDHH24MISS');
    DBMS_OUTPUT.PUT_LINE('##### REGISTRATION DAY TEST - started ' ||
                         TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI:SS') || ' by ' || USER);

    SELECT COUNT(*) INTO v_count FROM enrollments;
    DBMS_OUTPUT.PUT_LINE('Enrollments before the test: ' || v_count);

    -- -----------------------------------------------------------------
    -- Step 1: test conditions
    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Step 1: test conditions ---');
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

    SELECT status       INTO v_status FROM students WHERE student_id = 1049;
    SELECT max_students INTO v_max    FROM courses  WHERE course_id  = 115;
    DBMS_OUTPUT.PUT_LINE('Student 1049 status       : ' || v_status);
    DBMS_OUTPUT.PUT_LINE('Course 115 max_students   : ' || v_max);

    -- -----------------------------------------------------------------
    -- Step 2: the seven enrollment requests (T1 - T7), cursor FOR loop
    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Step 2: enrollment requests ---');
    FOR r IN (SELECT t.test_no, t.student_id, t.course_id, t.expected
              FROM  (SELECT 1 AS test_no, 1010 AS student_id, 103 AS course_id,
                            'Enrolled' AS expected FROM dual UNION ALL
                     SELECT 2, 1001, 101, 'Rejected: ALREADY ENROLLED'  FROM dual UNION ALL
                     SELECT 3, 1016, 110, 'Rejected: GPA TOO LOW'       FROM dual UNION ALL
                     SELECT 4, 1049, 104, 'Rejected: STUDENT NOT ACTIVE' FROM dual UNION ALL
                     SELECT 5, 1020, 115, 'Rejected: COURSE FULL'       FROM dual UNION ALL
                     SELECT 6, 9999, 101, 'Rejected: STUDENT NOT FOUND' FROM dual UNION ALL
                     SELECT 7, 1030, 999, 'Rejected: COURSE NOT FOUND'  FROM dual) t
              ORDER  BY t.test_no) LOOP
        pr_enroll_student(r.student_id, r.course_id, v_message);
        DBMS_OUTPUT.PUT_LINE('T' || r.test_no || '  Enroll ' || r.student_id
                             || ' in ' || r.course_id || '  =>  ' || v_message);
        add_result(r.test_no, 'Enroll ' || r.student_id || ' in ' || r.course_id,
                   r.expected, v_message, v_message LIKE r.expected || '%');
    END LOOP;

    -- -----------------------------------------------------------------
    -- Step 3: scores (T8 - T11)
    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Step 3: scores ---');

    -- T8: the enrollment_id of the NEW enrollment is found with SQL
    SELECT enrollment_id
    INTO   v_enrollment_id
    FROM   enrollments
    WHERE  student_id = 1010
    AND    course_id  = 103;
    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('T8   Score 87.3 for 1010 in 103 (enrollment '
                         || v_enrollment_id || ')  =>  ' || v_message);
    add_result(8, 'Score 87.3 for 1010 in 103', 'Score saved: 87.5 (B)',
               v_message, v_message = 'Score saved: 87.5 (B)');

    -- T9
    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9   Score 91.2 for enrollment 3  =>  ' || v_message);
    add_result(9, 'Score 91.2 for enrollment 3', 'Score saved: 91 (A)',
               v_message, v_message = 'Score saved: 91 (A)');

    -- T10 (the score must stay unchanged: read before and after)
    SELECT score INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
    pr_record_score(5, 105, v_message);
    SELECT score INTO v_score_now    FROM enrollments WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('T10  Score 105 for enrollment 5   =>  ' || v_message);
    DBMS_OUTPUT.PUT_LINE('     score of enrollment 5 is still ' || v_score_now);
    add_result(10, 'Score 105 for enrollment 5', 'Rejected, score unchanged',
               v_message, v_message LIKE 'Rejected%' AND v_score_now = v_score_before);

    -- T11
    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11  Score 80 for enrollment 9999 =>  ' || v_message);
    add_result(11, 'Score 80 for enrollment 9999', 'Rejected, enrollment not found',
               v_message, v_message LIKE 'Rejected%not found');

    -- -----------------------------------------------------------------
    -- Step 4: GPA recalculation (T12, T13)
    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Step 4: GPA ---');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    v_actual := TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00');
    DBMS_OUTPUT.PUT_LINE('T12  GPA of 1001: ' || v_actual);
    add_result(12, 'Recalculate GPA of 1001', '3.80 -> 3.57', v_actual,
               v_actual = '3.80 -> 3.57');

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    v_actual := TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00');
    DBMS_OUTPUT.PUT_LINE('T13  GPA of 1010: ' || v_actual);
    add_result(13, 'Recalculate GPA of 1010', '2.80 -> 3.05', v_actual,
               v_actual = '2.80 -> 3.05');

    -- -----------------------------------------------------------------
    -- Step 5: report
    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Step 5: course report ---');
    pr_course_report('Computer Science');

    -- -----------------------------------------------------------------
    -- Results table T1 - T13 (expected against actual)
    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Test results T1 - T13 ---');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 140, '-'));
    DBMS_OUTPUT.PUT_LINE(RPAD('Test', 6) || RPAD('Request', 30) || RPAD('Expected result', 34)
                         || RPAD('Actual result', 60) || 'Result');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 140, '-'));
    FOR i IN 1 .. 13 LOOP
        DBMS_OUTPUT.PUT_LINE(RPAD('T' || i, 6) || RPAD(SUBSTR(t_req(i), 1, 28), 30)
                             || RPAD(SUBSTR(t_exp(i), 1, 32), 34)
                             || RPAD(SUBSTR(t_act(i), 1, 58), 60) || t_res(i));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 140, '-'));
    DBMS_OUTPUT.PUT_LINE('T14 and T15 are shown by the SQL tables below (steps 6 and 7).');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('TEST FAILED: ' || SQLERRM);
        ROLLBACK;      -- never leave test data behind
        RAISE;
END;
/

-- ---------------------------------------------------------------------
-- Step 6: verification with SQL (still the same transaction)
-- ---------------------------------------------------------------------
PROMPT
PROMPT >> Step 6 (a): number of log rows per action for this run
COLUMN action FORMAT A20
SELECT action, COUNT(*) AS log_rows
FROM   registrar_log
WHERE  logged_at >= TO_DATE(:v_start, 'YYYYMMDDHH24MISS')
AND    logged_by  = USER
GROUP  BY action
ORDER  BY action;

PROMPT >> Step 6 (b): T14 - expected against actual
COLUMN test     FORMAT A5
COLUMN request  FORMAT A24
COLUMN expected FORMAT A68
COLUMN actual   FORMAT A68
COLUMN result   FORMAT A6
SELECT 'T14' AS test,
       'Log rows for this run' AS request,
       e.expected,
       a.actual,
       CASE WHEN a.actual = e.expected THEN 'PASS' ELSE 'CHECK' END AS result
FROM   (SELECT 'ENROLL 1, ENROLL_REJECTED 6, SCORE 2, SCORE_REJECTED 2, GPA_UPDATE 2'
               AS expected
        FROM dual) e,
       (SELECT LISTAGG(action || ' ' || cnt, ', ')
                 WITHIN GROUP (ORDER BY CASE action
                                            WHEN 'ENROLL'          THEN 1
                                            WHEN 'ENROLL_REJECTED' THEN 2
                                            WHEN 'SCORE'           THEN 3
                                            WHEN 'SCORE_REJECTED'  THEN 4
                                            ELSE 5
                                        END) AS actual
        FROM  (SELECT action, COUNT(*) AS cnt
               FROM   registrar_log
               WHERE  logged_at >= TO_DATE(:v_start, 'YYYYMMDDHH24MISS')
               AND    logged_by  = USER
               GROUP  BY action)) a;

PROMPT >> Step 6 (c): status of all functions and procedures (USER_OBJECTS)
COLUMN object_name FORMAT A28
COLUMN object_type FORMAT A12
COLUMN status      FORMAT A8
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND   (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
ORDER  BY object_type, object_name;

SELECT COUNT(*)                                          AS module_objects,
       SUM(CASE WHEN status = 'VALID' THEN 1 ELSE 0 END) AS valid_objects,
       SUM(CASE WHEN status <> 'VALID' THEN 1 ELSE 0 END) AS invalid_objects
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND   (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\');

-- ---------------------------------------------------------------------
-- Step 7: clean up - the test program decides to undo everything (R9)
-- ---------------------------------------------------------------------
ROLLBACK;

PROMPT
PROMPT >> Step 7 (a): after ROLLBACK, rows in the tables
SELECT (SELECT COUNT(*) FROM enrollments)                       AS enrollments_rows,
       (SELECT COUNT(*) FROM registrar_log
        WHERE  logged_at >= TO_DATE(:v_start, 'YYYYMMDDHH24MISS')) AS test_rows_in_log,
       (SELECT COUNT(*) FROM registrar_log)                     AS registrar_log_rows
FROM   dual;

PROMPT >> Step 7 (b): the test conditions and GPAs are restored
SELECT (SELECT status       FROM students WHERE student_id = 1049) AS status_1049,
       (SELECT max_students FROM courses  WHERE course_id  = 115)  AS max_students_115,
       (SELECT gpa          FROM students WHERE student_id = 1001) AS gpa_1001,
       (SELECT gpa          FROM students WHERE student_id = 1010) AS gpa_1010
FROM   dual;

PROMPT >> Step 7 (c): T15 - expected against actual
SELECT 'T15' AS test,
       'After ROLLBACK' AS request,
       '75 enrollments, no test rows in the log' AS expected,
       x.enr || ' enrollments, ' || x.log_rows || ' test rows in the log' AS actual,
       CASE WHEN x.enr = 75 AND x.log_rows = 0 THEN 'PASS' ELSE 'CHECK' END AS result
FROM  (SELECT (SELECT COUNT(*) FROM enrollments) AS enr,
              (SELECT COUNT(*) FROM registrar_log
               WHERE  logged_at >= TO_DATE(:v_start, 'YYYYMMDDHH24MISS')) AS log_rows
       FROM   dual) x;