-- 01_setup_and_baseline.sql(Phase 0)

-- Task 0.1: I created the REGISTRAR_LOG table to record every enrollment,
-- rejected enrollment, score change and GPA change. The log_id is the primary
-- key and gets its value from REGISTRAR_LOG_SEQ. logged_by and logged_at fill
-- themselves in with USER and SYSDATE when I don't give a value. The CHECK
-- constraint only lets the five allowed action names into the table.

CREATE TABLE registrar_log (
log_id NUMBER PRIMARY KEY,
action VARCHAR2(30) NOT NULL, 
student_id NUMBER,
course_id NUMBER,
details VARCHAR2(400),
logged_by  VARCHAR2(30)  DEFAULT USER,
logged_at   DATE DEFAULT SYSDATE,
CONSTRAINT chk_registrar_action CHECK (
action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE')
)
);

CREATE SEQUENCE registrar_log_seq START WITH 1;

-- Task 0.2(a)(capacity overview): For every course I show the course code, name,
-- max_students, how many Active enrollments it has, how many seats are left and
-- the fill rate in percent. I used a LEFT JOIN from courses to enrollments so
-- that courses with no enrollments still appear, and I put the Active condition
-- in the ON part so those empty courses are not filtered out again. COUNT on
-- enrollment_id counts only real enrollments (an empty course gives 0, not 1).
-- Seats left is max_students minus that count, and the fill rate is the count
-- divided by max_students times 100, rounded to 1 decimal. GROUP BY gives one
-- row per course (I included course_id so two courses can never be merged),
-- and ORDER BY sorts from the highest fill rate to the lowest.

SELECT c.course_id,
c.course_code,
c.course_name,
c.max_students,
COUNT(e.enrollment_id) AS active_enrollments,
c.max_students - COUNT(e.enrollment_id) AS seats_left,
ROUND(COUNT(e.enrollment_id) / c.max_students * 100, 1) AS fill_rate_pct
FROM courses c
LEFT JOIN enrollments e
ON e.course_id = c.course_id AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC;

-- Task 0.2(b)(GPA check): I list the students whose stored GPA is more than 0.5
-- away from the GPA that rule R7 would give them, and I show both values side
-- by side. In the subquery I take each student's graded scores only (score IS
-- NOT NULL), average them per student with GROUP BY, divide by 25 and round to
-- 2 decimals. LEAST caps the result at 4.00 so it can never go above the
-- maximum. I join that result to students and use ABS in the WHERE to keep only
-- the students whose stored GPA and calculated GPA differ by more than 0.5.

SELECT s.student_id, s.first_name, s.last_name,
s.gpa AS stored_gpa, calc.calc_gpa
FROM students s
JOIN (SELECT student_id, LEAST(ROUND(AVG(score) / 25, 2), 4.00) AS calc_gpa 
FROM enrollments
WHERE score IS NOT NULL
GROUP BY student_id) calc
ON calc.student_id = s.student_id
WHERE ABS(s.gpa - calc.calc_gpa) > 0.5;

-- Task 0.2(c)(waiting for grades): I list the students who have at least one
-- enrollment without a score, together with the number of courses still
-- ungraded. I used WHERE EXISTS with a subquery to keep only the students who
-- have at least one enrollment where score IS NULL, as the task asks for a
-- subquery and not a join. A second subquery in the SELECT list counts those
-- same ungraded enrollments for each student, so every row shows its own total.

SELECT s.student_id, s.first_name, s.last_name,
(SELECT COUNT(*) FROM enrollments e
 WHERE e.student_id = s.student_id
 AND e.score IS NULL) AS ungraded_courses
FROM students s
WHERE EXISTS (SELECT 1
FROM enrollments e
WHERE e.student_id = s.student_id
AND e.score IS NULL);

