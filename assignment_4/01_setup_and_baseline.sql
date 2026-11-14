-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Script  : 01_setup_and_baseline.sql  (Phase 0)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- Run as  : the lecturer user in XEPDB1
-- ============================================================
SET SERVEROUTPUT ON

-- 0.1 Log table and sequence
CREATE SEQUENCE REGISTRAR_LOG_SEQ
START WITH 1
INCREMENT BY 1;

CREATE TABLE REGISTRAR_LOG (
    log_id     NUMBER PRIMARY KEY,
    action     VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id  NUMBER,
    details    VARCHAR2(400),
    logged_by  VARCHAR2(30) DEFAULT USER,
    logged_at  DATE DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_action CHECK (
        action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')
    )
);

-- 0.2 SQL baseline
-- capacity overview
select c.course_code, c.course_name, c.max_students,
       count(e.student_id) as active_enrollments,
       (c.max_students - count(e.student_id)) as seats_left,
       round((count(e.student_id) * 100.0) / nullif(c.max_students, 0), 1) as fill_rate
from courses c
left join enrollments e on c.course_id = e.course_id and upper(e.status) = 'ACTIVE'
group by c.course_code, c.course_name, c.max_students
order by fill_rate desc;

-- gpa check
select s.first_name, s.last_name,
       least(4.00, round(avg(e.score) / 25, 2)) as calculated_gpa,
       s.gpa
from students s
join enrollments e on e.student_id = s.student_id
group by s.first_name, s.last_name, s.gpa
having abs(s.gpa - least(4.00, round(avg(e.score) / 25, 2))) > 0.5;

-- waiting for grades
SELECT s.first_name, s.last_name,
       (SELECT COUNT(*) FROM enrollments e
        WHERE e.student_id = s.student_id AND e.score IS NULL) AS ungraded_courses
FROM students s
WHERE EXISTS (SELECT 1 FROM enrollments e
              WHERE e.student_id = s.student_id AND e.score IS NULL);
