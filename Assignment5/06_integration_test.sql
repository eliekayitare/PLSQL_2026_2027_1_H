
-- ===========================================
-- Assignment 5 - Integration Testing
-- Student: Cyuzuzo Nyayiha Arsene
-- Student ID: 20251SEN176
-- ===========================================

SET SERVEROUTPUT ON;

-- P1: Successful enrollment
DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(
        p_student_id => 1010,
        p_course_id  => 103,
        p_message    => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P1: ' || v_message);
END;
/

-- Verify enrollment count
SELECT COUNT(*) AS enrollment_count
FROM enrollments;




-- P2: Duplicate enrollment rejection
DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(
        p_student_id   => 1001,
        p_course_code  => 'CS101',
        p_message      => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P2: ' || v_message);
END;
/




-- P3: Reject enrollment when GPA is too low
DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(
        p_student_id   => 1016,
        p_course_code  => 'CS501',
        p_message      => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P3: ' || v_message);
END;
/

-- Verify the enrollment count
SELECT COUNT(*) AS enrollment_count
FROM enrollments;






-- P4: Reject enrollment for an inactive student

UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(
        p_student_id => 1049,
        p_course_id  => 104,
        p_message    => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P4: ' || v_message);
END;
/

-- Restore student status for later tests.
UPDATE students
SET status = 'Active'
WHERE student_id = 1049;

-- Verify student status.
SELECT student_id, status
FROM students
WHERE student_id = 1049;





-- P5: Reject enrollment when a course is full

SAVEPOINT p5_check;

-- Temporarily reduce the course capacity.
UPDATE courses
SET max_students = 3
WHERE course_id = 115;

-- Verify available seats.
SELECT course_code,
       reg_util_pkg.seats_left(course_id) AS seats_left
FROM courses
WHERE course_id = 115;

-- Attempt enrollment.
DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(
        p_student_id   => 1020,
        p_course_code  => 'ENG101',
        p_message      => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P5: ' || v_message);
END;
/

-- Restore the original course capacity.
ROLLBACK TO p5_check;



-- P6: Reject enrollment for a nonexistent course

DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(
        p_student_id   => 1030,
        p_course_code  => 'XX999',
        p_message      => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P6: ' || v_message);
END;
/

-- Verify enrollment count remains unchanged.
SELECT COUNT(*) AS enrollment_count
FROM enrollments;


-- P7: Test overloaded seats_left functions

SET SERVEROUTPUT ON;

DECLARE
    v_seats_by_id   NUMBER;
    v_seats_by_code NUMBER;
BEGIN
    v_seats_by_id := reg_util_pkg.seats_left(103);

    v_seats_by_code := reg_util_pkg.seats_left('CS202');

    DBMS_OUTPUT.PUT_LINE(
        'P7 - Seats by course ID: ' || v_seats_by_id
    );

    DBMS_OUTPUT.PUT_LINE(
        'P7 - Seats by course code: ' || v_seats_by_code
    );
END;
/



-- P8: Record a valid score for Jack Anderson

SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);
    v_score   NUMBER;
    v_grade   VARCHAR2(2);
BEGIN
    registrar_pkg.record_score(
        p_enrollment_id => 76,
        p_score         => 87.3,
        p_message       => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P8: ' || v_message);

    SELECT score, grade
    INTO v_score, v_grade
    FROM enrollments
    WHERE enrollment_id = 76;

    DBMS_OUTPUT.PUT_LINE('Saved score: ' || v_score);
    DBMS_OUTPUT.PUT_LINE('Saved grade: ' || v_grade);
END;
/



-- P9: Reject an invalid score

SET SERVEROUTPUT ON;

DECLARE
    v_message      VARCHAR2(200);
    v_score_before NUMBER;
    v_score_after  NUMBER;
BEGIN
    -- Get the score before the test.
    SELECT score
    INTO v_score_before
    FROM enrollments
    WHERE enrollment_id = 5;

    -- Attempt to record an invalid score.
    registrar_pkg.record_score(
        p_enrollment_id => 5,
        p_score         => 105,
        p_message       => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P9: ' || v_message);

    -- Verify the original score was preserved.
    SELECT score
    INTO v_score_after
    FROM enrollments
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE(
        'Score before: ' || v_score_before
    );

    DBMS_OUTPUT.PUT_LINE(
        'Score after: ' || v_score_after
    );
END;
/


-- P10: Recalculate Jack Anderson's GPA

SET SERVEROUTPUT ON;

DECLARE
    v_old_gpa   NUMBER;
    v_new_gpa   NUMBER;
    v_saved_gpa NUMBER;
BEGIN
    registrar_pkg.recalculate_gpa(
        p_student_id => 1010,
        p_old_gpa    => v_old_gpa,
        p_new_gpa    => v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'P10 - Old GPA: ' || v_old_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'P10 - New GPA: ' || v_new_gpa
    );

    SELECT gpa
    INTO v_saved_gpa
    FROM students
    WHERE student_id = 1010;

    DBMS_OUTPUT.PUT_LINE(
        'GPA saved in database: ' || v_saved_gpa
    );
END;
/







-- P11: Verify tuition after enrollment

SET SERVEROUTPUT ON;

DECLARE
    v_tuition_1001 NUMBER;
    v_tuition_1010 NUMBER;
BEGIN
    v_tuition_1001 :=
        report_pkg.tuition_for_student(1001);

    v_tuition_1010 :=
        report_pkg.tuition_for_student(1010);

    DBMS_OUTPUT.PUT_LINE(
        'P11 - Student 1001 tuition: ' ||
        reg_util_pkg.format_rwf(v_tuition_1001)
    );

    DBMS_OUTPUT.PUT_LINE(
        'P11 - Student 1010 tuition: ' ||
        reg_util_pkg.format_rwf(v_tuition_1010)
    );
END;
/



-- P12: Verify registrar session counters

SET SERVEROUTPUT ON;

BEGIN
    registrar_pkg.print_session_summary;
END;
/


-- P13: Reset registrar session counters

SET SERVEROUTPUT ON;

BEGIN
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/



-- P14: Verify private function cannot be called

DECLARE
    v_reason VARCHAR2(200);
    v_result BOOLEAN;
BEGIN
    v_result := registrar_pkg.can_enroll(
        1010, 103, v_reason
    );
END;
/





-- P15: Final rollback verification

SET SERVEROUTPUT ON;

-- Undo all uncommitted integration test changes.
ROLLBACK;

-- Verify original enrollment count.
SELECT COUNT(*) AS enrollment_count
FROM enrollments;

-- Verify test logs were removed.
SELECT COUNT(*) AS log_count
FROM registrar_log;

-- Verify Jack Anderson's original GPA.
SELECT student_id, gpa, status
FROM students
WHERE student_id = 1010;

-- Verify ENG101's original capacity.
SELECT course_id, course_code, max_students
FROM courses
WHERE course_id = 115;

-- Verify Jack's temporary enrollment was removed.
SELECT COUNT(*) AS jack_cs202_enrollments
FROM enrollments
WHERE student_id = 1010
  AND course_id = 103;




