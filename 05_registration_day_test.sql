SET SERVEROUTPUT ON
-- ===========================================
-- PHASE 4: Registration Day integration test (single transaction, ends in ROLLBACK)
-- Author : Fiacre Mugisha | ID: 26854
-- ===========================================
DECLARE
  v_msg  VARCHAR2(200);
  v_enr  enrollments.enrollment_id%TYPE;
  v_old  students.gpa%TYPE;
  v_new  students.gpa%TYPE;
BEGIN
  -- Step 1: test conditions
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id = 115;

  -- Step 2: enrollment requests
  FOR r IN (SELECT 1010 sid, 103 cid FROM dual UNION ALL
            SELECT 1001, 101 FROM dual UNION ALL
            SELECT 1016, 110 FROM dual UNION ALL
            SELECT 1049, 104 FROM dual UNION ALL
            SELECT 1020, 115 FROM dual UNION ALL
            SELECT 9999, 101 FROM dual UNION ALL
            SELECT 1030, 999 FROM dual) LOOP
    pr_enroll_student(r.sid, r.cid, v_msg);
    DBMS_OUTPUT.PUT_LINE('Enroll ' || r.sid || ' in ' || r.cid || ': ' || v_msg);
  END LOOP;

  -- Step 3: scores
  SELECT enrollment_id INTO v_enr FROM enrollments
  WHERE  student_id = 1010 AND course_id = 103 AND status = 'Active';
  pr_record_score(v_enr, 87.3, v_msg); DBMS_OUTPUT.PUT_LINE('Score 87.3 (1010/103): ' || v_msg);
  pr_record_score(3, 91.2, v_msg);     DBMS_OUTPUT.PUT_LINE('Score 91.2 (enr 3): '   || v_msg);
  pr_record_score(5, 105, v_msg);      DBMS_OUTPUT.PUT_LINE('Score 105 (enr 5): '    || v_msg);
  pr_record_score(9999, 80, v_msg);    DBMS_OUTPUT.PUT_LINE('Score 80 (enr 9999): '  || v_msg);

  -- Step 4: GPA
  pr_recalculate_gpa(1001, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('GPA 1001: ' || v_old || ' -> ' || v_new);
  pr_recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('GPA 1010: ' || v_old || ' -> ' || v_new);

  -- Step 5: report
  pr_course_report('Computer Science');
END;
/

-- Step 6: verification (still inside the same transaction)
SELECT action, COUNT(*) AS rows_logged FROM registrar_log GROUP BY action ORDER BY action;

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT',
       'FN_STUDENT_AVERAGE','FN_CAN_ENROLL','PR_LOG_ACTION','PR_ROUND_SCORE',
       'PR_ENROLL_STUDENT','PR_RECORD_SCORE','PR_RECALCULATE_GPA',
       'PR_RECALCULATE_ALL_GPAS','PR_COURSE_REPORT')
ORDER  BY object_type, object_name;

-- Step 7: clean up
ROLLBACK;
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_after_rollback    FROM registrar_log;
   SELECT enrollment_id, course_id, status, score FROM enrollments WHERE student_id = 1010;
