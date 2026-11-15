SET SERVEROUTPUT ON;
-- ================================================
-- Names: Ikirezi Ange Monia
-- ID: 20251SEN323
-- ================================================
-- In this part, I created the REGISTRAR_LOG table to keep track of all actions performed in the registrar module.
-- I also created a sequence to generate unique log IDs automatically.
--This helps me record changes and know when and who performed them.
CREATE TABLE registrar_log ( log_id NUMBER CONSTRAINT registrar_log_pk PRIMARY KEY, action VARCHAR2(30) CONSTRAINT registrar_log_action_nn NOT NULL, student_id  NUMBER,
course_id   NUMBER, details     VARCHAR2(400), logged_by   VARCHAR2(30) DEFAULT USER, logged_at   DATE DEFAULT SYSDATE, CONSTRAINT registrar_log_action_ck 
CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);
 
CREATE SEQUENCE registrar_log_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE;
-- This query shows the capacity of every course including courses without enrollments 
-- I used a LEFT JOIN to keep all courses in the result COUNT to get active enrollments
-- and calculated the remaining seats and fill rate 
-- Finally, I sorted courses from the highest fill rate to the lowest
-- 0.2
SELECT c.course_code, c.course_name, c.max_students, COUNT(e.enrollment_id) AS active_enrollments,
 c.max_students - COUNT (e.enrollment_id) AS seats_left, ROUND(COUNT(e.enrollment_id) * 100 / NULLIF(c.max_students, 0), 1) AS fill_rate_pct
FROM   courses c
LEFT JOIN enrollments e ON  e.course_id = c.course_id AND e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC NULLS LAST, c.course_code;
-- This query compares students' stored GPA with the GPA calculated using rule R7
-- I used AVG to calculate the average of graded courses and applied the GPA formula
-- The HAVING clause helps me display only students whose GPA difference is greater than 0.5
-- GPA check 
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name, s.gpa AS stored_gpa, LEAST(ROUND(ROUND(AVG(e.score), 2) / 25, 2), 4) AS r7_gpa,
 ROUND(ABS(s.gpa - LEAST(ROUND(ROUND(AVG(e.score), 2) / 25, 2), 4)), 2)AS difference
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - LEAST(ROUND(ROUND(AVG(e.score), 2) / 25, 2), 4)) > 0.5
ORDER  BY difference DESC, s.student_id;
-- This query identifies students who still have courses without scores
-- I used a subquery to count their ungraded courses and EXISTS to check whether they have any missing grades
-- This helps me find students whose grades are still incomplete
-- waiting for grades
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name, (SELECT COUNT(*) FROM   enrollments e
 WHERE  e.student_id = s.student_id AND    e.score IS NULL) AS ungraded_courses FROM students s
WHERE  EXISTS (SELECT 1 FROM   enrollments e WHERE  e.student_id = s.student_id AND e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;