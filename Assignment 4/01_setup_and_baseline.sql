-- ============================================================
-- FILE: 01_setup_and_baseline.sql
-- PHASE 0: SETUP AND SQL BASELINE
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================
-- 0.1 REGISTRAR_LOG TABLE
-- ============================================================

CREATE TABLE registrar_log (
    log_id      NUMBER PRIMARY KEY,
    action      VARCHAR2(30) NOT NULL,
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30) DEFAULT USER,
    logged_at   DATE DEFAULT SYSDATE,

    CONSTRAINT registrar_log_action_ck
        CHECK (
            action IN (
                'ENROLL',
                'ENROLL_REJECTED',
                'SCORE',
                'SCORE_REJECTED',
                'GPA_UPDATE'
            )
        )
);

-- Sequence required by the assignment.
CREATE SEQUENCE registrar_log_seq
    START WITH 1
    INCREMENT BY 1;

-- ============================================================
-- 0.2 SQL BASELINE
-- ============================================================

-- ------------------------------------------------------------
-- BASELINE 1: CAPACITY OVERVIEW
-- Every course must appear, including courses with zero enrollments. -- Only Active enrollments are counted.
-- ------------------------------------------------------------

SELECT
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments,
    c.max_students - COUNT(e.enrollment_id) AS seats_left,

ROUND(
        CASE
            WHEN c.max_students = 0 THEN 0
            ELSE (COUNT(e.enrollment_id) / c.max_students) * 100
        END,
        1
    ) AS fill_rate_percent
FROM courses c
LEFT JOIN enrollments e
    ON e.course_id = c.course_id
   AND e.status = 'Active'
GROUP BY
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students
ORDER BY
    fill_rate_percent DESC,
    c.course_code;

-- ------------------------------------------------------------
-- BASELINE 2: GPA CHECK
-- Rule R7:
-- GPA = average of graded scores / 25, rounded to 2 decimal places, and never above 4.00.
-- ------------------------------------------------------------

SELECT
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa AS stored_gpa,
    ROUND(
        LEAST(
            4,
            (
                SELECT AVG(e.score) / 25
                FROM enrollments e
                WHERE e.student_id = s.student_id
                  AND e.score IS NOT NULL
            )
        ),
        2
    ) AS calculated_gpa,
    ROUND(
        ABS(
            s.gpa -
            ROUND(
                LEAST(
                    4,
                    (
                        SELECT AVG(e2.score) / 25
                        FROM enrollments e2
                        WHERE e2.student_id = s.student_id
                          AND e2.score IS NOT NULL
                    )
                ),
                2
            )
        ),
        2
    ) AS difference
FROM students s
WHERE
    (
        SELECT COUNT(*)
        FROM enrollments e3
        WHERE e3.student_id = s.student_id
          AND e3.score IS NOT NULL
    ) > 0
    AND ABS(
        s.gpa -
        ROUND(
            LEAST(
                4,
                (
                    SELECT AVG(e4.score) / 25
                    FROM enrollments e4
                    WHERE e4.student_id = s.student_id
                      AND e4.score IS NOT NULL
                )
            ),
            2
        )
    ) > 0.5
ORDER BY s.student_id;


-- ------------------------------------------------------------
-- BASELINE 3: WAITING FOR GRADES
-- Must use a subquery or EXISTS, NOT a JOIN.
-- ------------------------------------------------------------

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
    FROM enrollments e2
    WHERE e2.student_id = s.student_id
      AND e2.score IS NULL
)
ORDER BY s.student_id;