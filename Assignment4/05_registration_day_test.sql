--PHASE 4: Registration Day integration test

DECLARE
  v_msg     VARCHAR2(200);
  v_enr_id  enrollments.enrollment_id%TYPE;
  v_old     students.gpa%TYPE;
  v_new     students.gpa%TYPE;
BEGIN
  -- STEP 1: test conditions
  UPDATE students
  SET status = 'Suspended'
  WHERE student_id = 1049;

  UPDATE courses
  SET max_students = 3
  WHERE course_id = 115;

  DBMS_OUTPUT.PUT_LINE('--- STEP 2: enrollment requests ---');

  -- STEP 2: process the seven enrollment requests
  FOR q IN (
    SELECT 1 AS seq, 'T1' AS test, 1010 AS student_id, 103 AS course_id FROM dual
    UNION ALL
    SELECT 2, 'T2', 1001, 101 FROM dual
    UNION ALL
    SELECT 3, 'T3', 1016, 110 FROM dual
    UNION ALL
    SELECT 4, 'T4', 1049, 104 FROM dual
    UNION ALL
    SELECT 5, 'T5', 1020, 115 FROM dual
    UNION ALL
    SELECT 6, 'T6', 9999, 101 FROM dual
    UNION ALL
    SELECT 7, 'T7', 1030, 999 FROM dual
    ORDER BY 1
  ) LOOP
    pr_enroll_student(q.student_id, q.course_id, v_msg);
    DBMS_OUTPUT.PUT_LINE(q.test || ': ' || v_msg);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('--- STEP 3: scores ---');

  -- STEP 3: find the enrollment ID using SQL
  SELECT enrollment_id
  INTO v_enr_id
  FROM enrollments
  WHERE student_id = 1010
    AND course_id = 103;

  pr_record_score(v_enr_id, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('T8: ' || v_msg);

  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('T9: ' || v_msg);

  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('T10: ' || v_msg);

  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('T11: ' || v_msg);

  DBMS_OUTPUT.PUT_LINE('--- STEP 4: GPA ---');

  -- STEP 4: recalculate GPA for students 1001 and 1010
  pr_recalculate_gpa(1001, v_old, v_new);

  DBMS_OUTPUT.PUT_LINE(
    'T12: student 1001 GPA ' ||
    TO_CHAR(v_old, 'FM0.00') || ' -> ' ||
    TO_CHAR(v_new, 'FM0.00')
  );

  pr_recalculate_gpa(1010, v_old, v_new);

  DBMS_OUTPUT.PUT_LINE(
    'T13: student 1010 GPA ' ||
    TO_CHAR(v_old, 'FM0.00') || ' -> ' ||
    TO_CHAR(v_new, 'FM0.00')
  );

  DBMS_OUTPUT.PUT_LINE('--- STEP 5: report ---');

  -- STEP 5: generate the Computer Science report
  pr_course_report('Computer Science');

END;
/
