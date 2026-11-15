-- =====================================================================
-- 05_registration_day_test.sql                        PHASE 4
-- BISAGE ANNAH MELISSA | ID: 29800
-- Steps 1-6 run in ONE transaction and the script ends with ROLLBACK, so
-- it can be rerun with identical results. Autocommit must be OFF.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

VARIABLE v_base_log NUMBER

PROMPT === BEFORE THE TEST ===
SELECT (SELECT COUNT(*) FROM enrollments)   AS enrollments,
       (SELECT COUNT(*) FROM registrar_log) AS log_rows,
       (SELECT status FROM students WHERE student_id = 1049)    AS status_1049,
       (SELECT max_students FROM courses WHERE course_id = 115) AS max_course_115
  FROM dual;

BEGIN
  SELECT NVL(MAX(log_id), 0) INTO :v_base_log FROM registrar_log;   -- marks "this run"
END;
/

DECLARE
  v_msg    VARCHAR2(400);
  v_enr_id enrollments.enrollment_id%TYPE;
  v_old    students.gpa%TYPE;
  v_new    students.gpa%TYPE;
BEGIN
  -- ---------------- Step 1: test conditions ----------------
  DBMS_OUTPUT.PUT_LINE('=== STEP 1: TEST CONDITIONS ===');
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  DBMS_OUTPUT.PUT_LINE('Student 1049 -> Suspended (' || SQL%ROWCOUNT || ' row)');
  UPDATE courses SET max_students = 3 WHERE course_id = 115;
  DBMS_OUTPUT.PUT_LINE('Course 115 max_students -> 3 (' || SQL%ROWCOUNT || ' row)');

  -- ---------------- Step 2: seven enrollment requests ----------------
  DBMS_OUTPUT.PUT_LINE('=== STEP 2: ENROLLMENT REQUESTS ===');
  FOR req IN (SELECT 1010 AS sid, 103 AS cid FROM dual UNION ALL   -- T1 Enrolled
              SELECT 1001,        101        FROM dual UNION ALL   -- T2 ALREADY ENROLLED
              SELECT 1016,        110        FROM dual UNION ALL   -- T3 GPA TOO LOW
              SELECT 1049,        104        FROM dual UNION ALL   -- T4 STUDENT NOT ACTIVE
              SELECT 1020,        115        FROM dual UNION ALL   -- T5 COURSE FULL
              SELECT 9999,        101        FROM dual UNION ALL   -- T6 STUDENT NOT FOUND
              SELECT 1030,        999        FROM dual)            -- T7 COURSE NOT FOUND
  LOOP
    pr_enroll_student(req.sid, req.cid, v_msg);
    DBMS_OUTPUT.PUT_LINE('Student ' || req.sid || ' / course ' || req.cid || ' -> ' || v_msg);
  END LOOP;

  -- ---------------- Step 3: scores ----------------
  DBMS_OUTPUT.PUT_LINE('=== STEP 3: SCORES ===');
  SELECT enrollment_id INTO v_enr_id                       -- found with SQL, not typed
    FROM enrollments
   WHERE student_id = 1010 AND course_id = 103;

  pr_record_score(v_enr_id, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr_id || ' score 87.3 -> ' || v_msg);
  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('Enrollment 3 score 91.2 -> ' || v_msg);
  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('Enrollment 5 score 105 -> ' || v_msg);
  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('Enrollment 9999 score 80 -> ' || v_msg);

  -- ---------------- Step 4: GPA ----------------
  DBMS_OUTPUT.PUT_LINE('=== STEP 4: GPA RECALCULATION ===');
  FOR s IN (SELECT 1001 AS sid FROM dual UNION ALL SELECT 1010 FROM dual) LOOP
    pr_recalculate_gpa(s.sid, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('Student ' || s.sid || ' (' || fn_student_name(s.sid) ||
                         '): old GPA ' || NVL(TO_CHAR(v_old, 'FM0.00'), 'none') ||
                         ' -> new GPA ' || NVL(TO_CHAR(v_new, 'FM0.00'), 'none'));
  END LOOP;

  -- ---------------- Step 5: report ----------------
  DBMS_OUTPUT.PUT_LINE('=== STEP 5: COURSE REPORT ===');
  pr_course_report('Computer Science');
END;
/

-- ---------------- Step 6: verification (still inside the transaction) ----------------
PROMPT === STEP 6a: LOG ROWS PER ACTION FOR THIS RUN ===
SELECT action, COUNT(*) AS rows_logged
  FROM registrar_log
 WHERE log_id > :v_base_log
 GROUP BY action
 ORDER BY action;

PROMPT === STEP 6b: THE LOG ITSELF ===
SELECT log_id, action, student_id, course_id, details, logged_by,
       TO_CHAR(logged_at, 'HH24:MI:SS') AS logged_at
  FROM registrar_log
 WHERE log_id > :v_base_log
 ORDER BY log_id;

PROMPT === STEP 6c: ALL FUNCTIONS AND PROCEDURES VALID? ===
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
   AND (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
 ORDER BY object_type, object_name;

-- ---------------- Step 7: clean up ----------------
ROLLBACK;

PROMPT === STEP 7: AFTER ROLLBACK ===
SELECT (SELECT COUNT(*) FROM enrollments)                              AS enrollments,
       (SELECT COUNT(*) FROM registrar_log WHERE log_id > :v_base_log) AS test_log_rows,
       (SELECT status FROM students WHERE student_id = 1049)           AS status_1049,
       (SELECT max_students FROM courses WHERE course_id = 115)        AS max_course_115,
       (SELECT gpa FROM students WHERE student_id = 1001)              AS gpa_1001
  FROM dual;
  
  
  ROLLBACK;

SELECT MAX(enrollment_id) AS max_id FROM enrollments;

SELECT sequence_name, last_number, cache_size
  FROM user_sequences WHERE sequence_name = 'ENROLLMENT_SEQ';
  
  
  DECLARE
  v_start NUMBER;
BEGIN
  SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_start FROM enrollments;
  EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_seq';
  EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_seq START WITH ' || v_start ||
                    ' INCREMENT BY 1 NOCACHE';
  DBMS_OUTPUT.PUT_LINE('enrollment_seq recreated, starts at ' || v_start);
END;
/
  