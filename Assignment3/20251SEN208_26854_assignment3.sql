-- Enable DBMS_OUTPUT so PUT_LINE results are displayed (needed for all PL/SQL blocks below)
SET SERVEROUTPUT ON

-- ===========================================
-- TASK A1: SQL JOIN with GROUP BY, HAVING and RANK()
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

SELECT
    -- Combine first and last name into one column
    s.first_name || ' ' || s.last_name       AS full_name,
    -- COUNT(e.score) counts only non-NULL scores = number of graded courses
    COUNT(e.score)                           AS graded_courses,
    -- Average score rounded to 1 decimal place
    ROUND(AVG(e.score), 1)                   AS average_score,
    -- Best single score of the student
    MAX(e.score)                             AS highest_score,
    -- RANK() gives position by average score (highest = 1); ties share a rank
    RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank
FROM students s
JOIN enrollments e
      ON e.student_id = s.student_id         -- link each enrollment to its student
WHERE e.score IS NOT NULL                    -- ignore courses still in progress (NULL score)
GROUP BY s.student_id, s.first_name, s.last_name  -- one row per student
HAVING AVG(e.score) >= 85                    -- HAVING filters groups (WHERE cannot use AVG)
ORDER BY score_rank;                         -- show best student first


-- ===========================================
-- TASK A2: FOR Loop with CASE and IF/ELSIF
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

DECLARE
    -- %TYPE copies the datatype of the table column
    v_code      courses.course_code%TYPE;
    v_credits   courses.credits%TYPE;
    v_max       courses.max_students%TYPE;
    v_enrolled  NUMBER;                  -- number of students enrolled
    v_fill      NUMBER;                  -- fill rate in percent
    v_label     VARCHAR2(20);            -- demand label
    -- Counters for the final summary
    v_low       NUMBER := 0;
    v_moderate  NUMBER := 0;
    v_high      NUMBER := 0;
BEGIN
    -- Numeric FOR loop: i takes the values 101, 102, ... 115
    FOR i IN 101..115 LOOP
        -- Inner block so a missing course does not stop the whole loop
        BEGIN
            -- Get the course details (one row because course_id is unique)
            SELECT course_code, credits, max_students
              INTO v_code, v_credits, v_max
              FROM courses
             WHERE course_id = i;

            -- Count how many students are enrolled in this course
            SELECT COUNT(*) INTO v_enrolled
              FROM enrollments
             WHERE course_id = i;

            -- Fill rate = enrolled / max * 100; avoid division by zero if max is 0 or NULL
            v_fill := CASE WHEN NVL(v_max, 0) = 0 THEN 0
                           ELSE ROUND(v_enrolled / v_max * 100, 1) END;

            -- CASE assigns the demand label based on the fill rate
            v_label := CASE
                          WHEN v_fill < 20 THEN 'Low Demand'
                          WHEN v_fill < 50 THEN 'Moderate Demand'
                          ELSE 'High Demand'
                       END;

            -- IF/ELSIF/ELSE updates the matching counter
            IF v_label = 'Low Demand' THEN
                v_low := v_low + 1;
            ELSIF v_label = 'Moderate Demand' THEN
                v_moderate := v_moderate + 1;
            ELSE
                v_high := v_high + 1;
            END IF;

            -- Print one line per course (FM removes leading spaces in the number format)
            DBMS_OUTPUT.PUT_LINE(v_code || ' | Credits: ' || v_credits ||
                ' | Enrolled: ' || v_enrolled ||
                ' | Fill rate: ' || TO_CHAR(v_fill, 'FM990.0') || '% | ' || v_label);
        EXCEPTION
            -- Raised by SELECT INTO when the course_id does not exist
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Course ' || i || ' not found');
        END;
    END LOOP;

    -- Summary after the loop
    DBMS_OUTPUT.PUT_LINE('Low Demand: '      || v_low);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_moderate);
    DBMS_OUTPUT.PUT_LINE('High Demand: '     || v_high);
END;
/


-- ===========================================
-- TASK B1: Implicit Cursor with UPDATE (SQL%FOUND, SQL%ROWCOUNT)
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

BEGIN
    -- Oracle automatically creates an implicit cursor (SQL) for this UPDATE
    UPDATE enrollments
       SET status = 'Completed'
     WHERE score IS NOT NULL             -- only enrollments that have a score
       AND course_id IN (SELECT course_id
                           FROM courses
                          WHERE department = 'Mathematics');  -- subquery: Maths courses only

    -- SQL%FOUND is TRUE if the last statement affected at least one row
    IF SQL%FOUND THEN
        -- SQL%ROWCOUNT = number of rows affected by the UPDATE
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;

    -- Undo the update so the data stays unchanged
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- ===========================================
-- TASK B2: Implicit Cursor with DELETE (SQL%NOTFOUND, SQL%ISOPEN)
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

DECLARE
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE  := 999;   -- run 2: 105
BEGIN
    -- Delete the enrollment that matches the student and the course
    DELETE FROM enrollments
     WHERE student_id = v_student_id
       AND course_id  = v_course_id;

    -- SQL%NOTFOUND is TRUE when the DELETE removed no rows
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' ||
                             v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    -- Undo the delete so the data stays unchanged
    ROLLBACK;

    -- SQL%ISOPEN is always FALSE because Oracle opens the implicit cursor,
    -- runs the statement and closes the cursor automatically as soon as the
    -- statement finishes. By the time any code can test it, it is already closed.
END;
/


-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

DECLARE
    -- Explicit cursor: we control OPEN, FETCH and CLOSE ourselves
    CURSOR c_cohort IS
        SELECT student_id,
               first_name || ' ' || last_name AS full_name,
               email,
               gpa
          FROM students
         WHERE enrollment_date = DATE '2024-09-01'   -- DATE literal for the cohort start date
         ORDER BY gpa DESC;                          -- highest GPA first

    v_rec    c_cohort%ROWTYPE;   -- record with the same structure as one cursor row
    v_count  NUMBER := 0;        -- number of students fetched
    v_sum    NUMBER := 0;        -- running total of GPAs
BEGIN
    OPEN c_cohort;               -- 1. OPEN: runs the query
    LOOP
        FETCH c_cohort INTO v_rec;           -- 2. FETCH: get the next row
        EXIT WHEN c_cohort%NOTFOUND;         -- stop when there are no more rows

        v_count := v_count + 1;
        v_sum   := v_sum + v_rec.gpa;        -- accumulate GPA for the average

        DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_rec.full_name ||
            ' (' || v_rec.student_id || ') | ' || v_rec.email ||
            ' | GPA ' || TO_CHAR(v_rec.gpa, 'FM0.0'));
    END LOOP;
    CLOSE c_cohort;              -- 3. CLOSE: release the cursor

    -- Handle the empty cohort case (avoids division by zero)
    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No students in this cohort');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
        DBMS_OUTPUT.PUT_LINE('Cohort average GPA: ' ||
                             TO_CHAR(v_sum / v_count, 'FM0.00'));
    END IF;
END;
/


-- ===========================================
-- TASK C2: Explicit Cursor Attributes (%ISOPEN, %NOTFOUND, %ROWCOUNT)
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

DECLARE
    CURSOR c_emp IS
        SELECT employee_id,
               first_name || ' ' || last_name AS full_name,
               salary
          FROM employees
         ORDER BY salary DESC NULLS LAST;    -- NULL salaries go to the end

    v_rec c_emp%ROWTYPE;

    -- Local helper procedure that reports whether the cursor is open
    PROCEDURE show_state(p_label VARCHAR2) IS
    BEGIN
        -- %ISOPEN is TRUE after OPEN and FALSE before OPEN / after CLOSE
        IF c_emp%ISOPEN THEN
            DBMS_OUTPUT.PUT_LINE(p_label || ': cursor is OPEN');
        ELSE
            DBMS_OUTPUT.PUT_LINE(p_label || ': cursor is CLOSED');
        END IF;
    END;
BEGIN
    show_state('Before OPEN');
    OPEN c_emp;
    show_state('After OPEN');

    LOOP
        FETCH c_emp INTO v_rec;
        EXIT WHEN c_emp%NOTFOUND;            -- no more rows
        -- %ROWCOUNT = number of rows fetched so far
        DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_rec.full_name ||
                             ' - ' || v_rec.salary);
        EXIT WHEN c_emp%ROWCOUNT = 5;        -- stop after the 5th row (top 5 only)
    END LOOP;

    -- %ROWCOUNT is the number of rows fetched so far, not the size of the
    -- table. The loop stops after the 5th fetch, so it is 5 even though
    -- the cursor could return many more employees.
    DBMS_OUTPUT.PUT_LINE('%ROWCOUNT after loop: ' || c_emp%ROWCOUNT);

    CLOSE c_emp;
    show_state('After CLOSE');
END;
/


-- ===========================================
-- TASK D1: Parameterized Cursor with Nested FOR Loops
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

DECLARE
    -- Parameterized cursor: p_course_id is supplied each time the cursor is opened
    CURSOR c_roster (p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name,
               e.score,
               e.grade
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
         WHERE e.course_id = p_course_id
         ORDER BY e.score DESC NULLS LAST, s.last_name;   -- best scores first, ungraded last

    v_total   NUMBER;    -- students in the course
    v_graded  NUMBER;    -- students that have a score
    v_sum     NUMBER;    -- sum of scores (for the average)
BEGIN
    -- Outer loop: one iteration per selected course (cursor FOR loop with inline query)
    FOR c IN (SELECT course_id, course_name
                FROM courses
               WHERE course_id IN (101, 103, 110)
               ORDER BY course_id) LOOP

        DBMS_OUTPUT.PUT_LINE('=== ' || c.course_name || ' (' || c.course_id || ') ===');
        -- Reset the counters for every course
        v_total := 0;  v_graded := 0;  v_sum := 0;

        -- Inner loop: opens c_roster with the current course_id, fetches and closes automatically
        FOR r IN c_roster(c.course_id) LOOP
            v_total := v_total + 1;
            IF r.score IS NULL THEN
                -- NULL score means the course is still in progress
                DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | Not graded');
            ELSE
                v_graded := v_graded + 1;
                v_sum    := v_sum + r.score;
                DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | ' ||
                    TO_CHAR(r.score, 'FM990.0') || ' | ' || NVL(r.grade, '-'));
            END IF;
        END LOOP;

        -- Course summary
        IF v_total = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  No students enrolled');
        ELSE
            DBMS_OUTPUT.PUT_LINE('  Students: ' || v_total || ' | Graded: ' || v_graded ||
                ' | Average: ' ||
                CASE WHEN v_graded = 0 THEN 'n/a'     -- avoid dividing by zero
                     ELSE TO_CHAR(v_sum / v_graded, 'FM990.0') END);
        END IF;
    END LOOP;
END;
/


-- ===========================================
-- TASK D2: Parameterized Cursor with Two Parameters
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

DECLARE
    -- Cursor with two parameters: department name and minimum salary
    CURSOR c_above (p_department employees.department%TYPE,
                    p_min_salary NUMBER) IS
        SELECT first_name || ' ' || last_name AS full_name, salary
          FROM employees
         WHERE department = p_department     -- employees.department holds the department NAME
           AND salary > p_min_salary
         ORDER BY salary DESC;

    v_avg     NUMBER;            -- average salary of the current department
    v_listed  NUMBER;            -- employees listed in the current department
    v_total   NUMBER := 0;       -- employees listed overall
BEGIN
    -- Outer loop: one iteration per department
    FOR d IN (SELECT department_name FROM departments ORDER BY department_name) LOOP
        DBMS_OUTPUT.PUT_LINE('--- ' || d.department_name || ' ---');

        -- AVG returns NULL when the department has no employees
        SELECT AVG(salary) INTO v_avg
          FROM employees
         WHERE department = d.department_name;

        IF v_avg IS NULL THEN
            DBMS_OUTPUT.PUT_LINE('  No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE('  Average salary: ' || TO_CHAR(v_avg, 'FM999,999,990.00'));
            v_listed := 0;

            -- Inner loop: pass the department name and its average as the two parameters
            FOR e IN c_above(d.department_name, v_avg) LOOP
                v_listed := v_listed + 1;
                v_total  := v_total + 1;
                DBMS_OUTPUT.PUT_LINE('  ' || e.full_name || ' | ' ||
                    TO_CHAR(e.salary, 'FM999,999,990.00') || ' | +' ||
                    TO_CHAR(e.salary - v_avg, 'FM999,999,990.00') || ' above average');
            END LOOP;

            -- Nobody earned more than the average (e.g. everyone has the same salary)
            IF v_listed = 0 THEN
                DBMS_OUTPUT.PUT_LINE('  No employees above the average');
            END IF;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/


-- ===========================================
-- TASK E1: REF Cursor (SYS_REFCURSOR) with Dynamic Query Selection
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

DECLARE
    v_cursor   SYS_REFCURSOR;                -- cursor variable, not tied to one fixed query
    v_report   VARCHAR2(20) := 'HONOURS';    -- change per run: HONOURS, PROBATION, NEW_INTAKE, XYZ
    v_opened   BOOLEAN := FALSE;             -- TRUE only if a valid report was opened

    -- Variables that receive each fetched row (same order as the SELECT columns)
    v_id       students.student_id%TYPE;
    v_name     VARCHAR2(200);
    v_gpa      students.gpa%TYPE;
    v_enrolled students.enrollment_date%TYPE;
BEGIN
    -- UPPER/TRIM make the comparison case-insensitive and ignore extra spaces
    IF UPPER(TRIM(v_report)) = 'HONOURS' THEN
        -- OPEN ... FOR attaches a query to the cursor variable at run time
        OPEN v_cursor FOR
            SELECT student_id, first_name || ' ' || last_name AS full_name,
                   gpa, enrollment_date
              FROM students
             WHERE gpa >= 3.7                -- top students
             ORDER BY gpa DESC, student_id;
        v_opened := TRUE;
    ELSIF UPPER(TRIM(v_report)) = 'PROBATION' THEN
        OPEN v_cursor FOR
            SELECT student_id, first_name || ' ' || last_name AS full_name,
                   gpa, enrollment_date
              FROM students
             WHERE gpa < 3.0                 -- students at risk
             ORDER BY gpa ASC, student_id;
        v_opened := TRUE;
    ELSIF UPPER(TRIM(v_report)) = 'NEW_INTAKE' THEN
        OPEN v_cursor FOR
            SELECT student_id, first_name || ' ' || last_name AS full_name,
                   gpa, enrollment_date
              FROM students
             WHERE enrollment_date >= DATE '2024-09-01'   -- recent students
             ORDER BY enrollment_date DESC, student_id;
        v_opened := TRUE;
    ELSE
        -- No cursor was opened, so we must not FETCH or CLOSE it
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
    END IF;

    -- Only read from the cursor if it was opened
    IF v_opened THEN
        DBMS_OUTPUT.PUT_LINE('Report: ' || UPPER(TRIM(v_report)));
        LOOP
            FETCH v_cursor INTO v_id, v_name, v_gpa, v_enrolled;
            EXIT WHEN v_cursor%NOTFOUND;
            DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' ||
                TO_CHAR(v_gpa, 'FM0.00') || ' | ' ||
                TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
        END LOOP;

        -- %ROWCOUNT after the loop = total rows fetched
        DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cursor%ROWCOUNT);
        CLOSE v_cursor;
    END IF;
END;
/


-- ===========================================
-- TASK F1: Comprehensive Report with Multiple Explicit Cursors
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

DECLARE
    -- Cursor 1: all Computer Science courses
    CURSOR c_course IS
        SELECT course_id, course_code, course_name, instructor, max_students
          FROM courses
         WHERE department = 'Computer Science'
         ORDER BY course_code;

    -- Cursor 2 (parameterized): enrollments of one course with student names
    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
         WHERE e.course_id = p_course_id
         ORDER BY s.last_name, s.first_name;

    v_course      c_course%ROWTYPE;          -- one course row
    -- Per-course statistics
    v_enrolled    NUMBER;
    v_graded      NUMBER;
    v_sum         NUMBER;
    v_min         NUMBER;
    v_max         NUMBER;
    v_avg         NUMBER;
    v_label       VARCHAR2(20);
    v_below       NUMBER;                    -- count of below-average students
    v_names       VARCHAR2(4000);            -- their names as a comma-separated list

    -- Overall summary values
    v_courses     NUMBER := 0;
    v_total_below NUMBER := 0;
    v_best_avg    NUMBER;
    v_best_code   courses.course_code%TYPE;
BEGIN
    OPEN c_course;
    LOOP
        FETCH c_course INTO v_course;
        EXIT WHEN c_course%NOTFOUND;

        v_courses  := v_courses + 1;
        -- Reset all per-course variables so values do not carry over to the next course
        v_enrolled := 0;  v_graded := 0;  v_sum := 0;
        v_min := NULL;    v_max := NULL;  v_avg := NULL;
        v_below := 0;     v_names := NULL;

        -- Pass 1: count students and find total, minimum and maximum scores
        FOR r IN c_enr(v_course.course_id) LOOP
            v_enrolled := v_enrolled + 1;
            IF r.score IS NOT NULL THEN                  -- skip ungraded students
                v_graded := v_graded + 1;
                v_sum    := v_sum + r.score;
                IF v_min IS NULL OR r.score < v_min THEN v_min := r.score; END IF;
                IF v_max IS NULL OR r.score > v_max THEN v_max := r.score; END IF;
            END IF;
        END LOOP;

        -- The average is only possible when at least one score exists
        IF v_graded > 0 THEN
            v_avg := v_sum / v_graded;
        END IF;

        -- Performance label based on the average score
        v_label := CASE
                      WHEN v_graded = 0 THEN 'No results yet'
                      WHEN v_avg >= 85  THEN 'Strong'
                      WHEN v_avg >= 75  THEN 'Satisfactory'
                      ELSE 'Needs Attention'
                   END;

        -- Pass 2: the average is now known, so find students scoring below it
        IF v_graded > 0 THEN
            FOR r IN c_enr(v_course.course_id) LOOP
                IF r.score IS NOT NULL AND r.score < v_avg THEN
                    v_below := v_below + 1;
                    -- Add a comma separator only after the first name
                    v_names := v_names || CASE WHEN v_names IS NULL THEN '' ELSE ', ' END
                                       || r.full_name;
                END IF;
            END LOOP;
            v_total_below := v_total_below + v_below;

            -- Track the course with the highest average
            IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
                v_best_avg  := v_avg;
                v_best_code := v_course.course_code;
            END IF;
        END IF;

        -- Print the report for this course
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_code || ' - ' || v_course.course_name);
        DBMS_OUTPUT.PUT_LINE('  Instructor: ' || v_course.instructor);
        DBMS_OUTPUT.PUT_LINE('  Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
        DBMS_OUTPUT.PUT_LINE('  Graded: ' || v_graded);
        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('  Min: ' || TO_CHAR(v_min, 'FM990.0') ||
                                 ' | Max: ' || TO_CHAR(v_max, 'FM990.0') ||
                                 ' | Avg: ' || TO_CHAR(v_avg, 'FM990.00'));
        END IF;
        DBMS_OUTPUT.PUT_LINE('  Label: ' || v_label);
        DBMS_OUTPUT.PUT_LINE('  Below average (' || v_below || '): ' ||
                             NVL(v_names, 'None'));
        DBMS_OUTPUT.PUT_LINE('');                        -- blank line between courses
    END LOOP;
    CLOSE c_course;

    -- Overall summary after all courses
    DBMS_OUTPUT.PUT_LINE('===== SUMMARY =====');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
    DBMS_OUTPUT.PUT_LINE('Highest average: ' ||
        NVL(v_best_code || ' (' || TO_CHAR(v_best_avg, 'FM990.00') || ')', 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);
END;
/


-- ===========================================
-- TASK G1: Final Comprehensive Cursor Report (Computer Science Courses)
-- Student: Kibibi Consolee | ID: 20251SEN178
-- Student: Mugisha Fiacre  | ID: 26854
-- ===========================================

DECLARE
    -- Cursor 1: all Computer Science courses
    CURSOR c_course IS
        SELECT course_id, course_code, course_name, instructor, max_students
          FROM courses
         WHERE department = 'Computer Science'
         ORDER BY course_code;

    -- Cursor 2 (parameterized): enrollments of one course with student names
    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
         WHERE e.course_id = p_course_id
         ORDER BY s.last_name, s.first_name;

    v_course      c_course%ROWTYPE;          -- one course row
    -- Per-course statistics
    v_enrolled    NUMBER;
    v_graded      NUMBER;
    v_sum         NUMBER;
    v_min         NUMBER;
    v_max         NUMBER;
    v_avg         NUMBER;
    v_label       VARCHAR2(20);
    v_below       NUMBER;                    -- count of below-average students
    v_names       VARCHAR2(4000);            -- their names as a comma-separated list

    -- Overall summary values
    v_courses     NUMBER := 0;
    v_total_below NUMBER := 0;
    v_best_avg    NUMBER;
    v_best_code   courses.course_code%TYPE;
BEGIN
    OPEN c_course;
    LOOP
        FETCH c_course INTO v_course;
        EXIT WHEN c_course%NOTFOUND;

        v_courses  := v_courses + 1;
        -- Reset all per-course variables so values do not carry over to the next course
        v_enrolled := 0;  v_graded := 0;  v_sum := 0;
        v_min := NULL;    v_max := NULL;  v_avg := NULL;
        v_below := 0;     v_names := NULL;

        -- Pass 1: count students and find total, minimum and maximum scores
        FOR r IN c_enr(v_course.course_id) LOOP
            v_enrolled := v_enrolled + 1;
            IF r.score IS NOT NULL THEN                  -- skip ungraded students
                v_graded := v_graded + 1;
                v_sum    := v_sum + r.score;
                IF v_min IS NULL OR r.score < v_min THEN v_min := r.score; END IF;
                IF v_max IS NULL OR r.score > v_max THEN v_max := r.score; END IF;
            END IF;
        END LOOP;

        -- The average is only possible when at least one score exists
        IF v_graded > 0 THEN
            v_avg := v_sum / v_graded;
        END IF;

        -- Performance label based on the average score
        v_label := CASE
                      WHEN v_graded = 0 THEN 'No results yet'
                      WHEN v_avg >= 85  THEN 'Strong'
                      WHEN v_avg >= 75  THEN 'Satisfactory'
                      ELSE 'Needs Attention'
                   END;

        -- Pass 2: the average is now known, so find students scoring below it
        IF v_graded > 0 THEN
            FOR r IN c_enr(v_course.course_id) LOOP
                IF r.score IS NOT NULL AND r.score < v_avg THEN
                    v_below := v_below + 1;
                    -- Add a comma separator only after the first name
                    v_names := v_names || CASE WHEN v_names IS NULL THEN '' ELSE ', ' END
                                       || r.full_name;
                END IF;
            END LOOP;
            v_total_below := v_total_below + v_below;

            -- Track the course with the highest average
            IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
                v_best_avg  := v_avg;
                v_best_code := v_course.course_code;
            END IF;
        END IF;

        -- Print the report for this course
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_code || ' - ' || v_course.course_name);
        DBMS_OUTPUT.PUT_LINE('  Instructor: ' || v_course.instructor);
        DBMS_OUTPUT.PUT_LINE('  Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
        DBMS_OUTPUT.PUT_LINE('  Graded: ' || v_graded);
        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('  Min: ' || TO_CHAR(v_min, 'FM990.0') ||
                                 ' | Max: ' || TO_CHAR(v_max, 'FM990.0') ||
                                 ' | Avg: ' || TO_CHAR(v_avg, 'FM990.00'));
        END IF;
        DBMS_OUTPUT.PUT_LINE('  Label: ' || v_label);
        DBMS_OUTPUT.PUT_LINE('  Below average (' || v_below || '): ' ||
                             NVL(v_names, 'None'));
        DBMS_OUTPUT.PUT_LINE('');                        -- blank line between courses
    END LOOP;
    CLOSE c_course;

    -- Overall summary after all courses
    DBMS_OUTPUT.PUT_LINE('===== SUMMARY =====');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
    DBMS_OUTPUT.PUT_LINE('Highest average: ' ||
        NVL(v_best_code || ' (' || TO_CHAR(v_best_avg, 'FM990.00') || ')', 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);
END;
/
