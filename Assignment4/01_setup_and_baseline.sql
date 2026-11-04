-- =========================================== 
-- SCRIPT: 01_setup_and_baseline.sql
-- Purpose: Creates REGISTRAR_LOG table, sequence, 
-- and provides baseline SQL queries.
-- Author: Mugisha Adore Christian  ID: 28859
-- =========================================== 

-- Create the sequence starting at 1
CREATE SEQUENCE registrar_log_seq 
    START WITH 1 
    INCREMENT BY 1;

CREATE TABLE registrar_log (
    log_id      NUMBER PRIMARY KEY,
    action      VARCHAR2(30) NOT NULL
                CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')),
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30) DEFAULT USER,
    logged_at   DATE DEFAULT SYSDATE
);

--Capacity overview:

select
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS active_enrollments,
    c.max_students - COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS seats_left,
    ROUND((COUNT(CASE WHEN e.status = 'Active' THEN 1 END) / NULLIF(c.max_students, 0)) * 100, 1) AS fill_rate_percent
from courses c
left join enrollments e ON c.course_id = e.course_id
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate_percent desc;

-- GPA check:

select
    s.student_id,
    s.first_name,
    s.last_name, 
    s.gpa AS stored_gpa, 
    LEAST(ROUND(AVG(e.score)/25, 2), 4) AS calculated_gpa
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa
HAVING ABS(s.gpa - LEAST(ROUND(AVG(e.score)/25, 2), 4)) > 0.5;

-- Waiting for grades:

select
    s.student_id,
    s.first_name,
    s.last_name,
    (
        select COUNT(*) 
        from enrollments e 
        where e.student_id = s.student_id 
        and e.score IS NULL
    ) AS ungraded_count
from students s
where s.student_id IN (
    SELECT student_id 
    FROM enrollments 
    WHERE score IS NULL
);
