
CREATE OR REPLACE FUNCTION fn_letter_grade (p_score IN NUMBER)
RETURN VARCHAR2 IS
BEGIN
  IF p_score IS NULL THEN RETURN NULL; END IF;
  RETURN CASE WHEN p_score >= 90 THEN 'A'
              WHEN p_score >= 80 THEN 'B'
              WHEN p_score >= 70 THEN 'C'
              WHEN p_score >= 60 THEN 'D'
              ELSE 'F' END;
END fn_letter_grade;
/

-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (p_student_id IN students.student_id%TYPE)
RETURN VARCHAR2 IS
  v_name VARCHAR2(200);
BEGIN
  SELECT first_name || ' ' || last_name INTO v_name
  FROM   students WHERE student_id = p_student_id;
  RETURN v_name;
EXCEPTION
  WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
END fn_student_name;
/

--
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (p_course_id IN courses.course_id%TYPE)
RETURN NUMBER IS
  v_max   courses.max_students%TYPE;
  v_taken NUMBER;
BEGIN
  SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
  SELECT COUNT(*) INTO v_taken FROM enrollments
  WHERE  course_id = p_course_id AND status = 'Active';
  RETURN v_max - v_taken;
EXCEPTION
  WHEN NO_DATA_FOUND THEN RETURN NULL;
END fn_seats_left;
/


CREATE OR REPLACE FUNCTION fn_student_average (p_student_id IN students.student_id%TYPE)
RETURN NUMBER IS
  v_avg NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2) INTO v_avg
  FROM   enrollments
  WHERE  student_id = p_student_id AND score IS NOT NULL;
  RETURN v_avg;
END fn_student_average;
/

--
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE)
RETURN VARCHAR2 IS
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
  v_count  NUMBER;
BEGIN
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM students WHERE student_id = p_student_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
  END;
  IF NVL(v_status, 'x') <> 'Active' THEN RETURN 'STUDENT NOT ACTIVE'; END IF;

  BEGIN
    SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
  END;

  SELECT COUNT(*) INTO v_count FROM enrollments
  WHERE  student_id = p_student_id AND course_id = p_course_id AND status = 'Active';
  IF v_count > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;

  IF fn_seats_left(p_course_id) <= 0 THEN RETURN 'COURSE FULL'; END IF;

  IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = '5'
     AND NVL(v_gpa, 0) < 3.0 THEN
    RETURN 'GPA TOO LOW';
  END IF;
  RETURN 'OK';
END fn_can_enroll;
/

-- ---- Proof that every function works inside SQL ----
SELECT course_code, fn_seats_left(course_id) AS seats_left FROM courses;
SELECT student_id, fn_student_name(student_id) AS name,
       fn_student_average(student_id) AS avg_score,
       fn_letter_grade(fn_student_average(student_id)) AS letter,
       fn_can_enroll(student_id, 101) AS can_enroll_101
FROM   students;
SET LINESIZE 200
SET PAGESIZE 100
COLUMN name           FORMAT A20
COLUMN letter         FORMAT A6
COLUMN can_enroll_101 FORMAT A18