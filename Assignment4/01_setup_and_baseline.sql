-- ============================================================
-- Script 01 - Phase 0: Setup and SQL baseline
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- TASK 0.1: The log table and its sequence
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: create REGISTRAR_LOG (with the given columns, a
-- default USER and SYSDATE, and a CHECK on action) and the sequence
-- REGISTRAR_LOG_SEQ starting at 1.
-- My approach: logged_by and logged_at have DEFAULT USER / DEFAULT SYSDATE,
-- so every insert records who and when automatically (rule R8). The CHECK
-- constraint only allows the five action names, so a wrong word in the code
-- is rejected by the database. The two small blocks at the top drop the
-- table and sequence if they already exist, so I can re-run this script.
-- (A freshly installed database has nothing to drop, so the errors are ignored.)
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE registrar_log PURGE';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE registrar_log_seq';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/

CREATE TABLE registrar_log (
  log_id      NUMBER PRIMARY KEY,
  action      VARCHAR2(30) NOT NULL,
  student_id  NUMBER,
  course_id   NUMBER,
  details     VARCHAR2(400),
  logged_by   VARCHAR2(30) DEFAULT USER,
  logged_at   DATE DEFAULT SYSDATE,
  CONSTRAINT chk_registrar_log_action
    CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                      'SCORE_REJECTED', 'GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

-- ===========================================
-- TASK 0.2 (a): Capacity overview
-- Author :ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: for every course show code, name, max_students,
-- number of Active enrollments, seats left and fill rate in % (1 decimal),
-- including courses with no enrollments, highest fill rate first.
-- My approach: LEFT JOIN from COURSES to ENROLLMENTS so empty courses stay.
-- I put e.status = 'Active' inside the ON condition (not in WHERE),
-- because a WHERE would remove the courses that have no Active enrollments.
-- NULLIF avoids a division by zero if a course ever has max_students = 0.
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                                   AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)                  AS seats_left,
       ROUND(COUNT(e.enrollment_id) / NULLIF(c.max_students, 0) * 100, 1) AS fill_rate_pct
FROM   courses c
LEFT JOIN enrollments e
       ON e.course_id = c.course_id
      AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC;

-- ===========================================
-- TASK 0.2 (b): GPA check
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: list students whose stored GPA differs by more than
-- 0.5 from the GPA that rule R7 would give (average graded score / 25,
-- 2 decimals, never above 4.00), showing both values side by side.
-- My approach: a subquery (inline view) calculates each student's average
-- graded score; then I join it to STUDENTS and apply R7 with ROUND and
-- LEAST (LEAST caps the GPA at 4). WHERE ABS(difference) > 0.5 keeps only
-- the big differences. With the lab data this may return few or no rows;
-- that is fine, I just keep the output for the README.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name              AS student_name,
       s.gpa                                           AS stored_gpa,
       LEAST(ROUND(a.avg_score / 25, 2), 4)            AS r7_gpa
FROM   students s
JOIN  (SELECT student_id, ROUND(AVG(score), 2) AS avg_score
       FROM   enrollments
       WHERE  score IS NOT NULL
       GROUP BY student_id) a
       ON a.student_id = s.student_id
WHERE  ABS(s.gpa - LEAST(ROUND(a.avg_score / 25, 2), 4)) > 0.5
ORDER BY s.student_id;

-- ===========================================
-- TASK 0.2 (c): Waiting for grades
-- Author : ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: students with at least one enrollment without a
-- score, and how many ungraded courses each has. Use a subquery or EXISTS,
-- not a join.
-- My approach: EXISTS in the WHERE clause keeps only students that have an
-- ungraded enrollment, and a scalar subquery in the SELECT counts them.
-- No join, so no repeated rows.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
        AND    e.score IS NULL)             AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e2
               WHERE  e2.student_id = s.student_id
               AND    e2.score IS NULL)
ORDER BY ungraded_courses DESC, s.student_id; 
