-- ===========================================
-- FILE   : 01_setup_and_baseline.sql  (Phase 0)
-- Purpose: ENROLLMENT_AUDIT table, sequence and the three baseline SQL queries
-- Author : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================

CREATE TABLE enrollment_audit (
  audit_id      NUMBER PRIMARY KEY,
  enrollment_id NUMBER,
  student_id    NUMBER REFERENCES students(student_id),
  course_id     NUMBER REFERENCES courses(course_id),
  action        CHAR(1) NOT NULL CHECK (action IN ('I', 'U', 'D')),
  old_status    VARCHAR2(20),
  new_status    VARCHAR2(20),
  old_score     NUMBER,
  new_score     NUMBER,
  old_grade     VARCHAR2(10),
  new_grade     VARCHAR2(10),
  changed_by    VARCHAR2(30) DEFAULT USER NOT NULL,
  changed_at    TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE SEQUENCE enrollment_audit_seq
  START WITH 1
  INCREMENT BY 1
  NOCACHE;



-- 1. Grade mismatches (graded enrollments where stored grade != CASE grade)
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
         WHEN e.score >= 90 THEN 'A'
         WHEN e.score >= 80 THEN 'B'
         WHEN e.score >= 70 THEN 'C'
         WHEN e.score >= 60 THEN 'D'
         ELSE 'F'
       END AS correct_grade
  FROM enrollments e
  JOIN students s
    ON s.student_id = e.student_id
  JOIN courses c
    ON c.course_id = e.course_id
 WHERE e.score IS NOT NULL
   AND NVL(e.grade, 'X') != CASE
         WHEN e.score >= 90 THEN 'A'
         WHEN e.score >= 80 THEN 'B'
         WHEN e.score >= 70 THEN 'C'
         WHEN e.score >= 60 THEN 'D'
         ELSE 'F'
       END
 ORDER BY e.enrollment_id;

-- 2. Capacity check (courses where Active enrollments > max_students)
SELECT c.course_id,
       c.course_code,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments
  FROM courses c
  LEFT JOIN enrollments e
    ON e.course_id = c.course_id
   AND e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
 ORDER BY c.course_id;

-- 3. Formatting check (email not lowercase or first/last name not INITCAP)
SELECT student_id,
       first_name,
       last_name,
       email
  FROM students
 WHERE email != LOWER(email)
    OR first_name != INITCAP(first_name)
    OR last_name != INITCAP(last_name)
 ORDER BY student_id;