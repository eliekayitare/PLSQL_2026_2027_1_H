--PHASE 0
--0.1	The Log Table Creation
CREATE TABLE registrar_log (
  log_id     NUMBER PRIMARY KEY,
  action     VARCHAR2(30) NOT NULL,
  student_id NUMBER,
  course_id  NUMBER,
  details    VARCHAR2(400),
  logged_by  VARCHAR2(30) DEFAULT USER,
  logged_at  DATE DEFAULT SYSDATE,
  CONSTRAINT ck_registrar_log_action
    CHECK (action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);
--=========================================================================================
--0.2• Capacity overview:
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                                   AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)                  AS seats_left,
       ROUND(COUNT(e.enrollment_id) / c.max_students * 100, 1)  AS fill_rate_pct
FROM   courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC, c.course_code;

--=====================================================
--• GPA check:
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       s.gpa                              AS stored_gpa,
       g.r7_gpa                           AS r7_gpa
FROM   students s
JOIN  (SELECT student_id, LEAST(ROUND(AVG(score) / 25, 2), 4) AS r7_gpa
       FROM   enrollments
       WHERE  score IS NOT NULL
       GROUP  BY student_id) g ON g.student_id = s.student_id
WHERE  ABS(s.gpa - g.r7_gpa) > 0.5
ORDER  BY ABS(s.gpa - g.r7_gpa) DESC, s.student_id;

--• Waiting for grades:
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       (SELECT COUNT(*) FROM enrollments e
        WHERE  e.student_id = s.student_id AND e.score IS NULL) AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1 FROM enrollments e
               WHERE  e.student_id = s.student_id AND e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;

