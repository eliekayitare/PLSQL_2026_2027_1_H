-- Assignment 4 | Phase 0 | Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON

-- Log records are part of the caller's transaction (R8, R9).
CREATE TABLE registrar_log (
  log_id NUMBER PRIMARY KEY,
  action VARCHAR2(30) NOT NULL,
  student_id NUMBER,
  course_id NUMBER,
  details VARCHAR2(400),
  logged_by VARCHAR2(30) DEFAULT USER,
  logged_at DATE DEFAULT SYSDATE,
  CONSTRAINT registrar_log_action_ck CHECK
    (action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);
CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

PROMPT === PHASE 0: CAPACITY BASELINE ===
-- LEFT JOIN retains courses with zero active enrollments.
SELECT c.course_code, c.course_name, c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id) AS seats_left,
       ROUND(100 * COUNT(e.enrollment_id) / NULLIF(c.max_students,0),1) AS fill_rate_pct
FROM courses c LEFT JOIN enrollments e
  ON e.course_id = c.course_id AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC, c.course_code;

PROMPT === PHASE 0: GPA DIFFERENCES ABOVE 0.5 ===
-- Ignore students with no graded scores: R7 leaves their GPA unchanged.
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name,
       s.gpa AS stored_gpa,
       LEAST(4,ROUND(AVG(e.score)/25,2)) AS calculated_gpa
FROM students s JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - LEAST(4,ROUND(AVG(e.score)/25,2))) > 0.5
ORDER BY s.student_id;

PROMPT === PHASE 0: WAITING FOR GRADES ===
-- Correlated subquery, not a join.
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*) FROM enrollments e
         WHERE e.student_id = s.student_id AND e.score IS NULL) AS ungraded_courses
FROM students s
WHERE EXISTS (SELECT 1 FROM enrollments e
              WHERE e.student_id = s.student_id AND e.score IS NULL)
ORDER BY s.student_id;
