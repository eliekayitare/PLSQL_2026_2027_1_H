-- ============================================================
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Phase 3: registrar_pkg - private routines, state, initialization
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg
IS
    PROCEDURE enroll_student (p_student_id IN  NUMBER,
                              p_course_id  IN  NUMBER,
                              p_message    OUT VARCHAR2);

    PROCEDURE enroll_student (p_student_id  IN  NUMBER,
                              p_course_code IN  VARCHAR2,
                              p_message     OUT VARCHAR2);

    PROCEDURE record_score (p_enrollment_id IN  NUMBER,
                            p_score         IN  NUMBER,
                            p_message       OUT VARCHAR2);

    PROCEDURE recalculate_gpa (p_student_id IN  NUMBER,
                               p_old_gpa    OUT NUMBER,
                               p_new_gpa    OUT NUMBER);

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg
IS
    -- --------------------------------------------------------
    -- Private session state: lives in this session's memory
    -- only, never written to the database.
    -- --------------------------------------------------------
    g_enrolled        PLS_INTEGER := 0;   -- students enrolled
    g_rejected        PLS_INTEGER := 0;   -- enrollments rejected
    g_scores_saved    PLS_INTEGER := 0;
    g_scores_rejected PLS_INTEGER := 0;
    g_gpa_updates     PLS_INTEGER := 0;
    g_session_start   TIMESTAMP WITH TIME ZONE;   -- set in initialization
    g_semester        courses.semester%TYPE;      -- set in initialization

    -- ===========================================
    -- PROCEDURE: log_action (private)
    -- Purpose : writes one row to REGISTRAR_LOG
    -- Params  : p_action     IN VARCHAR2 (one of the c_log_* constants)
    --           p_student_id IN NUMBER
    --           p_course_id  IN NUMBER   DEFAULT NULL
    --           p_details    IN VARCHAR2 DEFAULT NULL
    -- Rules   : R8, R9 (no COMMIT: the caller decides)
    -- ===========================================
    PROCEDURE log_action (p_action     IN registrar_log.action%TYPE,
                          p_student_id IN registrar_log.student_id%TYPE,
                          p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
                          p_details    IN registrar_log.details%TYPE   DEFAULT NULL)
    IS
    BEGIN
        INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
        VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
                SUBSTR(p_details, 1, 400));
    END log_action;

    -- ===========================================
    -- FUNCTION: can_enroll (private)
    -- Purpose : checks whether a student may enroll in a course
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER
    -- Returns : 'OK' or the first rule that fails, in this order:
    --           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE',
    --           'COURSE NOT FOUND', 'ALREADY ENROLLED',
    --           'COURSE FULL', 'GPA TOO LOW'
    -- Rules   : R1, R2, R3 (reg_util_pkg.seats_left), R4
    -- ===========================================
    FUNCTION can_enroll (p_student_id IN NUMBER,
                         p_course_id  IN NUMBER) RETURN VARCHAR2
    IS
        v_status      students.status%TYPE;
        v_gpa         students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_count       PLS_INTEGER;
    BEGIN
        BEGIN
            SELECT status, gpa
            INTO   v_status, v_gpa
            FROM   students
            WHERE  student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- R1
        IF v_status IS NULL OR v_status != reg_constants_pkg.c_status_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        BEGIN
            SELECT course_code
            INTO   v_course_code
            FROM   courses
            WHERE  course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- R2
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  student_id = p_student_id
        AND    course_id  = p_course_id;

        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- R3
        IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- R4: first digit of the course number gives the level (CS501 -> 5)
        IF TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]'))
               = reg_constants_pkg.c_restricted_level
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500_level THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- ===========================================
    -- PROCEDURE: enroll_student (version 1, by course ID)
    -- Purpose : enrolls a student after checking every rule
    -- Params  : p_student_id IN  NUMBER
    --           p_course_id  IN  NUMBER
    --           p_message    OUT VARCHAR2
    --             'Enrolled: [name] in [code] ([semester])' or
    --             'Rejected: [reason]'
    -- Rules   : R1-R4 (can_enroll), R8 (log_action), R9
    -- ===========================================
    PROCEDURE enroll_student (p_student_id IN  NUMBER,
                              p_course_id  IN  NUMBER,
                              p_message    OUT VARCHAR2)
    IS
        v_result      VARCHAR2(30);
        v_course_code courses.course_code%TYPE;
    BEGIN
        v_result := can_enroll(p_student_id, p_course_id);

        IF v_result = 'OK' THEN
            SELECT course_code
            INTO   v_course_code
            FROM   courses
            WHERE  course_id = p_course_id;

            INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                     enrollment_date, status)
            VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                    TRUNC(SYSDATE), reg_constants_pkg.c_status_active);

            log_action(reg_constants_pkg.c_log_enroll, p_student_id, p_course_id,
                       'Enrolled in ' || v_course_code);
            g_enrolled := g_enrolled + 1;

            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                         || ' in ' || v_course_code || ' (' || g_semester || ')';
        ELSE
            log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id,
                       p_course_id, v_result);
            g_rejected := g_rejected + 1;

            p_message := 'Rejected: ' || v_result;
        END IF;
    EXCEPTION
        -- safety net: UNIQUE(student_id, course_id) fired anyway
        WHEN DUP_VAL_ON_INDEX THEN
            log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id,
                       p_course_id, 'ALREADY ENROLLED');
            g_rejected := g_rejected + 1;
            p_message  := 'Rejected: ALREADY ENROLLED';
    END enroll_student;

    -- ===========================================
    -- PROCEDURE: enroll_student (version 2, by course code)
    -- Purpose : finds the course_id for a code such as 'CS202' and
    --           calls version 1, so the enrollment logic exists once
    -- Params  : p_student_id  IN  NUMBER
    --           p_course_code IN  VARCHAR2
    --           p_message     OUT VARCHAR2
    -- Rules   : same as version 1. An unknown code leaves the
    --           course_id NULL, and version 1 rejects it with
    --           'COURSE NOT FOUND' (logged and counted there).
    -- ===========================================
    PROCEDURE enroll_student (p_student_id  IN  NUMBER,
                              p_course_code IN  VARCHAR2,
                              p_message     OUT VARCHAR2)
    IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        BEGIN
            SELECT course_id
            INTO   v_course_id
            FROM   courses
            WHERE  course_code = UPPER(TRIM(p_course_code));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_course_id := NULL;   -- COURSE NOT FOUND
        END;

        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    -- ===========================================
    -- PROCEDURE: record_score
    -- Purpose : validates, rounds and saves a score and its grade
    -- Params  : p_enrollment_id IN  NUMBER
    --           p_score         IN  NUMBER
    --           p_message       OUT VARCHAR2
    --             'Score saved: 87.5 (B)' or 'Rejected: [reason]'
    -- Rules   : R5 (range + reg_util_pkg.round_score),
    --           R6 (reg_util_pkg.letter_grade), R8, R9
    -- ===========================================
    PROCEDURE record_score (p_enrollment_id IN  NUMBER,
                            p_score         IN  NUMBER,
                            p_message       OUT VARCHAR2)
    IS
        v_score      enrollments.score%TYPE;
        v_grade      enrollments.grade%TYPE;
        v_old_score  enrollments.score%TYPE;
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
    BEGIN
        BEGIN
            SELECT score, student_id, course_id
            INTO   v_old_score, v_student_id, v_course_id
            FROM   enrollments
            WHERE  enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                log_action(reg_constants_pkg.c_log_score_rejected, NULL, NULL,
                           'Enrollment ' || p_enrollment_id || ' not found');
                g_scores_rejected := g_scores_rejected + 1;
                p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
                RETURN;
        END;

        -- R5: range check on the value that was given
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN
            log_action(reg_constants_pkg.c_log_score_rejected, v_student_id,
                       v_course_id,
                       'Enrollment ' || p_enrollment_id || ': score '
                       || NVL(TO_CHAR(p_score), 'NULL')
                       || ' out of range, score unchanged');
            g_scores_rejected := g_scores_rejected + 1;
            p_message := 'Rejected: score ' || NVL(TO_CHAR(p_score), 'NULL')
                         || ' must be between ' || reg_constants_pkg.c_score_min
                         || ' and ' || reg_constants_pkg.c_score_max
                         || ', score unchanged';
            RETURN;
        END IF;

        v_score := reg_util_pkg.round_score(p_score);   -- R5
        v_grade := reg_util_pkg.letter_grade(v_score);  -- R6

        UPDATE enrollments
        SET    score = v_score,
               grade = v_grade
        WHERE  enrollment_id = p_enrollment_id;

        log_action(reg_constants_pkg.c_log_score, v_student_id, v_course_id,
                   'Enrollment ' || p_enrollment_id || ': '
                   || NVL(TO_CHAR(v_old_score), 'NULL') || ' -> '
                   || v_score || ' (' || v_grade || ')');
        g_scores_saved := g_scores_saved + 1;

        p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0')
                     || ' (' || v_grade || ')';
    END record_score;

    -- ===========================================
    -- PROCEDURE: recalculate_gpa
    -- Purpose : recalculates and saves one student's GPA
    -- Params  : p_student_id IN  NUMBER
    --           p_old_gpa    OUT NUMBER (GPA before)
    --           p_new_gpa    OUT NUMBER (GPA after; = old when
    --                                    nothing is graded)
    -- Rules   : R7 (average / divisor, rounded, capped at max,
    --           only when at least one course is graded), R8, R9
    -- ===========================================
    PROCEDURE recalculate_gpa (p_student_id IN  NUMBER,
                               p_old_gpa    OUT NUMBER,
                               p_new_gpa    OUT NUMBER)
    IS
        v_avg NUMBER;
    BEGIN
        SELECT gpa
        INTO   p_old_gpa
        FROM   students
        WHERE  student_id = p_student_id;

        -- AVG ignores NULL scores; NULL when nothing is graded
        SELECT AVG(score)
        INTO   v_avg
        FROM   enrollments
        WHERE  student_id = p_student_id;

        IF v_avg IS NULL THEN
            p_new_gpa := p_old_gpa;   -- R7: no graded course, no change
            RETURN;
        END IF;

        p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor,
                                 reg_constants_pkg.c_gpa_decimals),
                           reg_constants_pkg.c_gpa_max);

        IF p_old_gpa IS NULL OR p_new_gpa != p_old_gpa THEN
            UPDATE students
            SET    gpa = p_new_gpa
            WHERE  student_id = p_student_id;

            log_action(reg_constants_pkg.c_log_gpa_update, p_student_id, NULL,
                       'GPA ' || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'NULL')
                       || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00'));
            g_gpa_updates := g_gpa_updates + 1;
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN   -- unknown student
            p_old_gpa := NULL;
            p_new_gpa := NULL;
    END recalculate_gpa;

    -- ===========================================
    -- PROCEDURE: print_session_summary
    -- Purpose : prints this session's counters and start time
    -- Params  : none
    -- Rules   : none (reads package state only, writes nothing)
    -- ===========================================
    PROCEDURE print_session_summary
    IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('--- Registrar session summary ---');
        DBMS_OUTPUT.PUT_LINE('Session started : '
                             || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Semester        : ' || g_semester);
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates);
    END print_session_summary;

    -- ===========================================
    -- PROCEDURE: reset_session
    -- Purpose : sets every counter back to zero
    --           (start time and semester are kept)
    -- Params  : none
    -- ===========================================
    PROCEDURE reset_session
    IS
    BEGIN
        g_enrolled        := 0;
        g_rejected        := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpa_updates     := 0;
    END reset_session;

-- ------------------------------------------------------------
-- Initialization section: runs once per session, the first
-- time anything in the package is used.
-- ------------------------------------------------------------
BEGIN
    g_session_start := SYSTIMESTAMP;

    -- all courses share one semester; MAX avoids TOO_MANY_ROWS
    SELECT MAX(semester)
    INTO   g_semester
    FROM   courses;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/

-- ------------------------------------------------------------
-- Proof 1: both parts compiled and VALID
-- ------------------------------------------------------------
COLUMN object_name FORMAT A16
COLUMN object_type FORMAT A14
COLUMN status      FORMAT A8
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER  BY object_type;

-- ------------------------------------------------------------
-- Proof 2 (README question 2): initialization runs only once.
-- First call: 'registrar_pkg loaded for ...' is printed.
-- Second call in the same session: no 'loaded' line.
-- Then open a NEW connection and run one of these blocks again
-- to see the 'loaded' line return.
-- ------------------------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('>> first call in this session');
    registrar_pkg.print_session_summary;
END;
/

BEGIN
    DBMS_OUTPUT.PUT_LINE('>> second call in this session');
    registrar_pkg.print_session_summary;
END;
/

-- ------------------------------------------------------------
-- Proof 3: quick smoke test of the public procedures,
-- undone with ROLLBACK (the full test is in Phase 5)
-- ------------------------------------------------------------
DECLARE
    v_msg     VARCHAR2(200);
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    registrar_pkg.enroll_student(1012, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('enroll 1012 in 103      : ' || v_msg);
    registrar_pkg.enroll_student(1012, 'cs202', v_msg);
    DBMS_OUTPUT.PUT_LINE('enroll 1012 in cs202    : ' || v_msg);
    registrar_pkg.enroll_student(9999, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('enroll 9999 in XX999    : ' || v_msg);
    registrar_pkg.record_score(9999, 50, v_msg);
    DBMS_OUTPUT.PUT_LINE('score 50 for enr 9999   : ' || v_msg);
    registrar_pkg.recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('GPA 1001                : '
                         || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> '
                         || TO_CHAR(v_new_gpa, 'FM0.00'));
    registrar_pkg.print_session_summary;
END;
/
ROLLBACK;

-- start the next script with all counters at zero
BEGIN
    registrar_pkg.reset_session;
END;
/