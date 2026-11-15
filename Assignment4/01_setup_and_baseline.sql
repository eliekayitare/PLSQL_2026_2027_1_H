
-- =====================================================================
-- STEP A  (schema LECTURER)  -- creates objects, deletes NO data
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ---------------------------------------------------------------------
-- A1. Task 0.1: REGISTRAR_LOG + REGISTRAR_LOG_SEQ
-- ---------------------------------------------------------------------
CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE registrar_log (
  log_id      NUMBER         CONSTRAINT pk_registrar_log PRIMARY KEY,
  action      VARCHAR2(30)   NOT NULL
              CONSTRAINT ck_registrar_log_action
              CHECK (action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE')),
  student_id  NUMBER,
  course_id   NUMBER,
  details     VARCHAR2(400),
  logged_by   VARCHAR2(30)   DEFAULT USER,
  logged_at   DATE           DEFAULT SYSDATE
);

-- ---------------------------------------------------------------------
-- A2. Sequence for ENROLLMENTS.ENROLLMENT_ID (the column has no default)

-- ---------------------------------------------------------------------
SELECT sequence_name, last_number FROM user_sequences;   -- see what already exists

DECLARE
  v_start NUMBER;
BEGIN
  SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_start FROM enrollments;
  EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_seq START WITH ' || v_start ||
                    ' INCREMENT BY 1 NOCACHE';
  DBMS_OUTPUT.PUT_LINE('enrollment_seq created, starts at ' || v_start);
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('enrollment_seq already exists - check its last_number above');
  ELSE RAISE; END IF;
END;
/

SELECT c.constraint_name, c.constraint_type, cc.column_name, cc.position
  FROM user_constraints c
  JOIN user_cons_columns cc ON cc.constraint_name = c.constraint_name
 WHERE c.table_name = 'ENROLLMENTS'
 ORDER BY c.constraint_name, cc.position;

-- ---------------------------------------------------------------------
-- A3. Task 0.2: SQL BASELINE  
-- ---------------------------------------------------------------------
 Q1 CAPACITY OVERVIEW
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                                   AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)                  AS seats_left,
       ROUND(COUNT(e.enrollment_id) * 100 / c.max_students, 1)  AS fill_rate_pct
  FROM courses c
  LEFT JOIN enrollments e
         ON e.course_id = c.course_id
        AND e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
 ORDER BY fill_rate_pct DESC, c.course_code;

 Q2 GPA CHECK 
SELECT s.student_id,
       s.first_name || ' ' || s.last_name  AS student_name,
       s.gpa                               AS stored_gpa,
       g.calc_gpa                          AS rule_r7_gpa,
       ABS(s.gpa - g.calc_gpa)             AS difference
  FROM students s
  JOIN (SELECT student_id,
               LEAST(ROUND(AVG(score) / 25, 2), 4.00) AS calc_gpa
          FROM enrollments
         WHERE score IS NOT NULL
         GROUP BY student_id) g
    ON g.student_id = s.student_id
 WHERE ABS(s.gpa - g.calc_gpa) > 0.5
 ORDER BY difference DESC;

Q3 WAITING FOR GRADES
SELECT s.student_id,
       s.first_name || ' ' || s.last_name  AS student_name,
       (SELECT COUNT(*)
          FROM enrollments e2
         WHERE e2.student_id = s.student_id
           AND e2.status = 'Active'
           AND e2.score IS NULL)           AS ungraded_courses
  FROM students s
 WHERE EXISTS (SELECT 1
                 FROM enrollments e
                WHERE e.student_id = s.student_id
                  AND e.status = 'Active'
                  AND e.score IS NULL)
 ORDER BY ungraded_courses DESC, s.student_id;
 
 
 
 
 
 
 