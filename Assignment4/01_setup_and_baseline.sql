
-- ============================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- COURSE: INSY 8311 - DATABASE DEVELOPMENT WITH PL/SQL
-- ASSIGNMENT 4: THE AUCA REGISTRAR MODULE
-- PHASE 0: SETUP AND SQL BASELINE
--
-- Student Name: NYIRIHIRWE Mike Oneal
-- Student ID  : 20251SEN107
-- ============================================================


-- ============================================================
-- PHASE 0.1: CREATE REGISTRAR_LOG TABLE
-- Description:
-- This table stores all actions performed by the Registrar
-- Module, including enrollments, rejected requests, score
-- changes and GPA updates.
-- ============================================================

CREATE TABLE registrar_log (
    log_id NUMBER PRIMARY KEY,
    action VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id NUMBER,
    details VARCHAR2(400),
    logged_by VARCHAR2(30) DEFAULT USER,
    logged_at DATE DEFAULT SYSDATE,

    CONSTRAINT chk_registrar_action CHECK (
        action IN (
            'ENROLL',
            'ENROLL_REJECTED',
            'SCORE',
            'SCORE_REJECTED',
            'GPA_UPDATE'
        )
    )
);


-- ============================================================
-- PHASE 0.1: CREATE REGISTRAR_LOG_SEQ SEQUENCE
-- Description:
-- Automatically generates unique IDs for the registrar log.
-- ============================================================

CREATE SEQUENCE registrar_log_seq
START WITH 1
INCREMENT BY 1
NOCACHE;


-- ============================================================
-- PHASE 0.2: CAPACITY OVERVIEW
-- Description:
-- Displays every course, its maximum capacity, number of
-- active enrollments, remaining seats and fill rate.
-- Courses without enrollments are also displayed.
-- ============================================================

SELECT
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(
        CASE
            WHEN e.status = 'Active' THEN 1
        END
    ) AS active_enrollments,

    c.max_students -
    COUNT(
        CASE
            WHEN e.status = 'Active' THEN 1
        END
    ) AS seats_left,

    ROUND(
        COUNT(
            CASE
                WHEN e.status = 'Active' THEN 1
            END
        ) / NULLIF(c.max_students, 0) * 100,
        1
    ) AS fill_rate

FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id

GROUP BY
    c.course_code,
    c.course_name,
    c.max_students

ORDER BY fill_rate DESC NULLS LAST;


-- ============================================================
-- PHASE 0.2: GPA CHECK
-- Description:
-- Compares each student's stored GPA with the GPA calculated
-- from graded scores using Rule R7.
-- Displays students whose GPA differs by more than 0.5.
-- ============================================================

SELECT
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa AS stored_gpa,

    ROUND(
        LEAST(AVG(e.score) / 25, 4),
        2
    ) AS calculated_gpa

FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id

WHERE e.score IS NOT NULL

GROUP BY
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa

HAVING ABS(
    s.gpa - LEAST(AVG(e.score) / 25, 4)
) > 0.5;


-- ============================================================
-- PHASE 0.2: STUDENTS WAITING FOR GRADES
-- Description:
-- Finds students who have at least one enrollment without
-- a score and counts their ungraded courses.
-- Uses EXISTS as required by the assignment.
-- ============================================================

SELECT
    s.student_id,
    s.first_name,
    s.last_name,

    (
        SELECT COUNT(*)
        FROM enrollments e
        WHERE e.student_id = s.student_id
          AND e.score IS NULL
    ) AS ungraded_courses

FROM students s

WHERE EXISTS (
    SELECT 1
    FROM enrollments e
    WHERE e.student_id = s.student_id
      AND e.score IS NULL
);
