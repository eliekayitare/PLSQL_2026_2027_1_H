-- =====================================================================
-- FILE    : 04_registrar_pkg.sql                 (Phase 3)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS

    PROCEDURE enroll_student (p_student_id  IN  NUMBER,
                              p_course_id   IN  NUMBER,
                              p_message     OUT VARCHAR2);

    PROCEDURE enroll_student (p_student_id  IN  NUMBER,
                              p_course_code IN  VARCHAR2,
                              p_message     OUT VARCHAR2);

    PROCEDURE record_score   (p_enrollment_id IN  NUMBER,
                              p_score         IN  NUMBER,
                              p_message       OUT VARCHAR2);

    PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER);

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;

END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

    -- =================================================================
    -- PRIVATE constants: result codes of can_enroll
    -- =================================================================
    c_ok                  CONSTANT VARCHAR2(30) := 'OK';
    c_student_not_found   CONSTANT VARCHAR2(30) := 'STUDENT NOT FOUND';
    c_student_not_active  CONSTANT VARCHAR2(30) := 'STUDENT NOT ACTIVE';
    c_course_not_found    CONSTANT VARCHAR2(30) := 'COURSE NOT FOUND';
    c_already_enrolled    CONSTANT VARCHAR2(30) := 'ALREADY ENROLLED';
    c_course_full         CONSTANT VARCHAR2(30) := 'COURSE FULL';
    c_gpa_too_low         CONSTANT VARCHAR2(30) := 'GPA TOO LOW';

    -- =================================================================
    -- PRIVATE session state (lives for the whole database session)
    -- =================================================================
    g_enrolled          PLS_INTEGER := 0;
    g_rejected          PLS_INTEGER := 0;
    g_scores_saved      PLS_INTEGER := 0;
    g_scores_rejected   PLS_INTEGER := 0;
    g_gpa_updated       PLS_INTEGER := 0;
    g_session_start     TIMESTAMP WITH TIME ZONE;
    g_semester          courses.semester%TYPE;

    -- -----------------------------------------------------------------
    -- log_action  (PRIVATE)
    -- Purpose : write one row to REGISTRAR_LOG
    -- Params  : p_action IN, p_student_id IN, p_course_id IN, p_details IN
    -- Rules   : R8; R9 (no COMMIT - the row belongs to the caller's
    --           transaction and disappears on ROLLBACK)
    -- -----------------------------------------------------------------
    PROCEDURE log_action (p_action     IN VARCHAR2,
                          p_student_id IN NUMBER,
                          p_course_id  IN NUMBER,
                          p_details    IN VARCHAR2) IS
    BEGIN
        INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
        VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
                SUBSTR(p_details, 1, 400));
    END log_action;

    -- -----------------------------------------------------------------
    -- course_level  (PRIVATE)
    -- Purpose : level of a course from its code, e.g. 'CS501' -> 500
    -- Params  : p_course_code IN VARCHAR2
    -- Rules   : used for R4; NULL when the code has no number
    -- -----------------------------------------------------------------
    FUNCTION course_level (p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_number NUMBER;
    BEGIN
        v_number := TO_NUMBER(REGEXP_SUBSTR(p_course_code, '[0-9]+'));
        RETURN TRUNC(v_number / reg_constants_pkg.c_course_level_size)
               * reg_constants_pkg.c_course_level_size;
    EXCEPTION
        WHEN VALUE_ERROR THEN
            RETURN NULL;
    END course_level;

    -- -----------------------------------------------------------------
    -- can_enroll  (PRIVATE)
    -- Purpose : check whether a student may enroll in a course
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER
    -- Returns : 'OK' or the FIRST failing rule, in this order:
    --           STUDENT NOT FOUND, STUDENT NOT ACTIVE (R1),
    --           COURSE NOT FOUND, ALREADY ENROLLED (R2),
    --           COURSE FULL (R3), GPA TOO LOW (R4)
    -- -----------------------------------------------------------------
    FUNCTION can_enroll (p_student_id IN NUMBER,
                         p_course_id  IN NUMBER) RETURN VARCHAR2 IS
        v_status   students.status%TYPE;
        v_gpa      students.gpa%TYPE;
        v_code     courses.course_code%TYPE;
        v_existing PLS_INTEGER;
    BEGIN
        BEGIN
            SELECT status, gpa
              INTO v_status, v_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN c_student_not_found;
        END;

        IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
            RETURN c_student_not_active;                       -- R1
        END IF;

        BEGIN
            SELECT course_code
              INTO v_code
              FROM courses
             WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN c_course_not_found;
        END;

        SELECT COUNT(*)
          INTO v_existing
          FROM enrollments
         WHERE student_id = p_student_id
           AND course_id  = p_course_id;

        IF v_existing > 0 THEN
            RETURN c_already_enrolled;                         -- R2
        END IF;

        IF NVL(reg_util_pkg.seats_left(p_course_id), 0) <= 0 THEN
            RETURN c_course_full;                              -- R3
        END IF;

        IF course_level(v_code) = reg_constants_pkg.c_restricted_level
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_restricted THEN
            RETURN c_gpa_too_low;                              -- R4
        END IF;

        RETURN c_ok;
    END can_enroll;

    -- -----------------------------------------------------------------
    -- reject_enrollment  (PRIVATE)
    -- Purpose : common handling of a rejected enrollment
    -- Params  : p_student_id IN, p_course_id IN, p_reason IN,
    --           p_details IN (extra text for the log), p_message OUT
    -- Rules   : R8 (ENROLL_REJECTED logged), counts the rejection
    -- -----------------------------------------------------------------
    PROCEDURE reject_enrollment (p_student_id IN  NUMBER,
                                 p_course_id  IN  NUMBER,
                                 p_reason     IN  VARCHAR2,
                                 p_details    IN  VARCHAR2,
                                 p_message    OUT VARCHAR2) IS
    BEGIN
        log_action(reg_constants_pkg.c_act_enroll_rejected,
                   p_student_id, p_course_id,
                   p_reason || CASE WHEN p_details IS NOT NULL
                                    THEN ' - ' || p_details END);
        g_rejected := g_rejected + 1;
        p_message  := 'Rejected: ' || p_reason;
    END reject_enrollment;

    -- -----------------------------------------------------------------
    -- enroll_student (by course ID)  (PUBLIC)
    -- Purpose : enroll a student after checking all rules
    -- Params  : p_student_id IN, p_course_id IN, p_message OUT
    -- Rules   : R1-R4 via can_enroll, R8 logging, R9 no COMMIT.
    --           Message: 'Enrolled: [name] in [code] ([semester])'
    --                 or 'Rejected: [reason]'
    -- -----------------------------------------------------------------
    PROCEDURE enroll_student (p_student_id  IN  NUMBER,
                              p_course_id   IN  NUMBER,
                              p_message     OUT VARCHAR2) IS
        v_result VARCHAR2(30);
        v_code   courses.course_code%TYPE;
    BEGIN
        v_result := can_enroll(p_student_id, p_course_id);

        IF v_result = c_ok THEN
            SELECT course_code INTO v_code
              FROM courses
             WHERE course_id = p_course_id;

            INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                     enrollment_date, grade, score, status)
            VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                    SYSDATE, NULL, NULL, reg_constants_pkg.c_enrollment_active);

            log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
                       'Enrolled in ' || v_code);
            g_enrolled := g_enrolled + 1;

            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                         || ' in ' || v_code || ' (' || g_semester || ')';
        ELSE
            reject_enrollment(p_student_id, p_course_id, v_result,
                              'course id ' || p_course_id, p_message);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            p_message := 'Error: ' || SQLERRM;
    END enroll_student;

    -- -----------------------------------------------------------------
    -- enroll_student (by course code)  (PUBLIC)
    -- Purpose : find the course_id from the code, then call the ID
    --           version (enrollment logic exists only once)
    -- Params  : p_student_id IN, p_course_code IN, p_message OUT
    -- Rules   : 'COURSE NOT FOUND' when the code does not exist (logged, R8)
    -- -----------------------------------------------------------------
    PROCEDURE enroll_student (p_student_id  IN  NUMBER,
                              p_course_code IN  VARCHAR2,
                              p_message     OUT VARCHAR2) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        BEGIN
            SELECT course_id
              INTO v_course_id
              FROM courses
             WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_course_id := NULL;
        END;

        IF v_course_id IS NULL THEN
            reject_enrollment(p_student_id, NULL, c_course_not_found,
                              'course code ' || p_course_code, p_message);
        ELSE
            enroll_student(p_student_id, v_course_id, p_message);  -- ID version
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            p_message := 'Error: ' || SQLERRM;
    END enroll_student;

    -- -----------------------------------------------------------------
    -- record_score  (PUBLIC)
    -- Purpose : validate, round and store a score and its letter grade
    -- Params  : p_enrollment_id IN, p_score IN, p_message OUT
    -- Rules   : R5 (0-100, rounded to 0.5), R6 (grade), R8 (SCORE /
    --           SCORE_REJECTED logged), R9.
    --           Message: 'Score saved: 87.5 (B)' or 'Rejected: ...'
    -- -----------------------------------------------------------------
    PROCEDURE record_score (p_enrollment_id IN  NUMBER,
                            p_score         IN  NUMBER,
                            p_message       OUT VARCHAR2) IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_old_score  enrollments.score%TYPE;
        v_new_score  enrollments.score%TYPE;
        v_grade      enrollments.grade%TYPE;
    BEGIN
        BEGIN
            SELECT student_id, course_id, score
              INTO v_student_id, v_course_id, v_old_score
              FROM enrollments
             WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                           'Enrollment ' || p_enrollment_id || ' not found');
                g_scores_rejected := g_scores_rejected + 1;
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                RETURN;
        END;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN
            log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                       'Enrollment ' || p_enrollment_id || ': invalid score '
                       || NVL(TO_CHAR(p_score), 'NULL'));
            g_scores_rejected := g_scores_rejected + 1;
            p_message := 'Rejected: score ' || NVL(TO_CHAR(p_score), 'NULL')
                         || ' must be between ' || reg_constants_pkg.c_score_min
                         || ' and ' || reg_constants_pkg.c_score_max
                         || ' (score unchanged)';
            RETURN;
        END IF;

        v_new_score := reg_util_pkg.round_score(p_score);
        v_grade     := reg_util_pkg.letter_grade(v_new_score);

        UPDATE enrollments
           SET score = v_new_score,
               grade = v_grade
         WHERE enrollment_id = p_enrollment_id;

        log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
                   'Enrollment ' || p_enrollment_id || ': '
                   || NVL(TO_CHAR(v_old_score), 'NULL') || ' -> '
                   || TO_CHAR(v_new_score) || ' (' || v_grade || ')');
        g_scores_saved := g_scores_saved + 1;

        p_message := 'Score saved: ' || TO_CHAR(v_new_score, 'FM990.0')
                     || ' (' || v_grade || ')';
    EXCEPTION
        WHEN OTHERS THEN
            p_message := 'Error: ' || SQLERRM;
    END record_score;

    -- -----------------------------------------------------------------
    -- recalculate_gpa  (PUBLIC)
    -- Purpose : recompute and store a student's GPA
    -- Params  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
    -- Rules   : R7 avg(graded scores)/25, 2 decimals, max 4.00, only
    --           when at least one course is graded (otherwise new = old,
    --           nothing stored); R8 GPA_UPDATE logged; R9.
    --           Unknown student -> both OUT values NULL.
    -- -----------------------------------------------------------------
    PROCEDURE recalculate_gpa (p_student_id IN  NUMBER,
                               p_old_gpa    OUT NUMBER,
                               p_new_gpa    OUT NUMBER) IS
        v_graded PLS_INTEGER;
        v_avg    NUMBER;
    BEGIN
        BEGIN
            SELECT gpa INTO p_old_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_old_gpa := NULL;
                p_new_gpa := NULL;
                RETURN;
        END;

        SELECT COUNT(score), AVG(score)
          INTO v_graded, v_avg
          FROM enrollments
         WHERE student_id = p_student_id
           AND score IS NOT NULL;

        IF v_graded = 0 THEN
            p_new_gpa := p_old_gpa;          -- R7: nothing graded, keep GPA
            RETURN;
        END IF;

        p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor,
                                 reg_constants_pkg.c_gpa_decimals),
                           reg_constants_pkg.c_gpa_max);

        UPDATE students
           SET gpa = p_new_gpa
         WHERE student_id = p_student_id;

        log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                   'GPA ' || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'NULL')
                   || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00')
                   || ' (' || v_graded || ' graded courses)');
        g_gpa_updated := g_gpa_updated + 1;
    END recalculate_gpa;

    -- -----------------------------------------------------------------
    -- print_session_summary  (PUBLIC)
    -- Purpose : print the session counters and the session start time
    -- Params  : none
    -- Rules   : reads package state only, writes nothing to the database
    -- -----------------------------------------------------------------
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('--- Registrar session summary ---');
        DBMS_OUTPUT.PUT_LINE('Session started : '
                             || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Semester        : ' || g_semester);
        DBMS_OUTPUT.PUT_LINE('Enrolled ' || g_enrolled
                             || ', Rejected '        || g_rejected
                             || ', Scores saved '    || g_scores_saved
                             || ', Scores rejected ' || g_scores_rejected
                             || ', GPA updates '     || g_gpa_updated);
    END print_session_summary;

    -- -----------------------------------------------------------------
    -- reset_session  (PUBLIC)
    -- Purpose : set every session counter back to zero
    -- Params  : none
    -- Rules   : start time and semester are kept
    -- -----------------------------------------------------------------
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled        := 0;
        g_rejected        := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpa_updated     := 0;
    END reset_session;

-- =====================================================================
-- INITIALIZATION SECTION - runs once per session, on first use
-- =====================================================================
BEGIN
    g_session_start := SYSTIMESTAMP;

    -- current semester = the semester most courses are offered in
    BEGIN
        SELECT semester
          INTO g_semester
          FROM (SELECT semester, COUNT(*) AS cnt
                  FROM courses
                 WHERE semester IS NOT NULL
                 GROUP BY semester
                 ORDER BY cnt DESC, semester DESC)
         WHERE ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_semester := 'Unknown semester';
    END;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/

-- Verify compilation
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG';

-- ---------------------------------------------------------------------
-- README question 2 demo (no data is changed here)
-- Run the two blocks: the "loaded" line appears only on the FIRST call
-- of the session. Then disconnect/reconnect and run again: it appears
-- again with a new start time.
-- ---------------------------------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- first call ---');
    registrar_pkg.print_session_summary;
END;
/
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- second call, same session ---');
    registrar_pkg.print_session_summary;
END;
/
