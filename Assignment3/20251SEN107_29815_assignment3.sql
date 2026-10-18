-- ===========================================================
-- ASSIGNMENT 3: Cursors and Advanced Data Processing
-- INSY 8311 - Database Development with PL/SQL
-- Branch / file name: 20251SEN107_29815_assignment3
-- Students: NYIRIHIRWE Mike Oneal (20251SEN107)
--           NKURUNZIZA Andy Umberto (29815)
-- ===========================================================
-- Run this first so DBMS_OUTPUT lines are visible.
SET SERVEROUTPUT ON


-- ===========================================
-- TASK A1: SQL: JOIN, GROUP BY, HAVING and RANK()
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: join students to enrollments, ignore ungraded rows (score IS NULL),
-- group by student, keep only groups whose average is 85 or more (HAVING),
-- and rank the students by average score with RANK().
-- RANK() gives tied students the same rank and then skips numbers.
-- WHERE filters rows BEFORE grouping; HAVING filters groups AFTER grouping.
SELECT
   s.first_name || ' ' || s.last_name        AS full_name,
   COUNT(e.score)                            AS graded_courses,
   ROUND(AVG(e.score), 1)                    AS average_score,
   MAX(e.score)                              AS highest_score,
   RANK() OVER (ORDER BY AVG(e.score) DESC)  AS score_rank
FROM students s
JOIN enrollments e
     ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY score_rank;


-- ===========================================
-- TASK A2: PL/SQL Fundamentals: FOR loop, SELECT INTO, CASE and IF (no cursors)
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: a numeric FOR loop goes through course_id 101 to 115. For each course
-- we use SELECT INTO (one row) to read the course and a second SELECT INTO to
-- count its enrollments. A CASE gives the demand label and IF statements count
-- how many courses fall in each label.
-- Note: this runs 2 queries per course (30 queries in total). A cursor would
-- be more efficient (see the README).
DECLARE
   v_code      courses.course_code%TYPE;
   v_credits   courses.credits%TYPE;
   v_max       courses.max_students%TYPE;
   v_enrolled  NUMBER;
   v_fill      NUMBER;
   v_label     VARCHAR2(20);
   v_low       NUMBER := 0;
   v_moderate  NUMBER := 0;
   v_high      NUMBER := 0;
BEGIN
   FOR i IN 101..115 LOOP
      BEGIN
         -- One row only, because course_id is unique
         SELECT course_code, credits, max_students
           INTO v_code, v_credits, v_max
           FROM courses
          WHERE course_id = i;

         SELECT COUNT(*) INTO v_enrolled
           FROM enrollments
          WHERE course_id = i;

         -- Fill rate = enrolled / max * 100. Avoid dividing by zero or NULL.
         v_fill := CASE WHEN NVL(v_max, 0) = 0 THEN 0
                        ELSE ROUND(v_enrolled / v_max * 100, 1) END;

         v_label := CASE
                       WHEN v_fill < 20 THEN 'Low Demand'
                       WHEN v_fill < 50 THEN 'Moderate Demand'
                       ELSE 'High Demand'
                    END;

         -- Keep a count for each label
         IF v_label = 'Low Demand' THEN
            v_low := v_low + 1;
         ELSIF v_label = 'Moderate Demand' THEN
            v_moderate := v_moderate + 1;
         ELSE
            v_high := v_high + 1;
         END IF;

         DBMS_OUTPUT.PUT_LINE(v_code || ' | Credits: ' || v_credits ||
                              ' | Enrolled: ' || v_enrolled ||
                              ' | Fill rate: ' || TO_CHAR(v_fill, 'FM990.0') ||
                              '% | ' || v_label);
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            -- The course id does not exist, so skip it
            DBMS_OUTPUT.PUT_LINE('Course ' || i || ' not found');
      END;
   END LOOP;

   DBMS_OUTPUT.PUT_LINE('Low Demand: '      || v_low);
   DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_moderate);
   DBMS_OUTPUT.PUT_LINE('High Demand: '     || v_high);
END;
/


-- ===========================================
-- TASK B1: Implicit Cursor: SQL%FOUND and SQL%ROWCOUNT
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: one UPDATE finds the Mathematics courses with a subquery (no typed
-- course ids). Right after the UPDATE we read SQL%FOUND and SQL%ROWCOUNT,
-- because the next SQL statement would overwrite them.
-- The block ends with ROLLBACK so the data stays as it was in the lab setup.
-- COMMIT would have made the 'Completed' status permanent for every user.
BEGIN
   UPDATE enrollments
      SET status = 'Completed'
    WHERE score IS NOT NULL
      AND course_id IN (SELECT course_id
                          FROM courses
                         WHERE department = 'Mathematics');

   IF SQL%FOUND THEN
      DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
   ELSE
      DBMS_OUTPUT.PUT_LINE('No enrollments updated');
   END IF;

   ROLLBACK;   -- undo the update (COMMIT would have saved it permanently)
   DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- ===========================================
-- TASK B2 (run 1: course 999): Implicit Cursor: SQL%NOTFOUND
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: DELETE the enrollment that matches both the student and the course,
-- then test SQL%NOTFOUND straight after the DELETE.
-- ROLLBACK at the end keeps the data unchanged. COMMIT would have made the
-- deletion permanent.
-- Why SQL%ISOPEN is always FALSE: Oracle opens the implicit cursor, runs the
-- statement and closes the cursor automatically as soon as the statement
-- finishes. By the time any code can test it, it is already closed.
DECLARE
   v_student_id enrollments.student_id%TYPE := 1050;
   v_course_id  enrollments.course_id%TYPE  := 999;
BEGIN
   DELETE FROM enrollments
    WHERE student_id = v_student_id
      AND course_id  = v_course_id;

   IF SQL%NOTFOUND THEN
      DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' ||
                           v_student_id || ' in course ' || v_course_id);
   ELSE
      DBMS_OUTPUT.PUT_LINE('Enrollment removed');
   END IF;

   ROLLBACK;   -- undo the delete (COMMIT would have saved it permanently)
END;
/


-- ===========================================
-- TASK B2 (run 2: course 105): Implicit Cursor: SQL%NOTFOUND
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: DELETE the enrollment that matches both the student and the course,
-- then test SQL%NOTFOUND straight after the DELETE.
-- ROLLBACK at the end keeps the data unchanged. COMMIT would have made the
-- deletion permanent.
-- Why SQL%ISOPEN is always FALSE: Oracle opens the implicit cursor, runs the
-- statement and closes the cursor automatically as soon as the statement
-- finishes. By the time any code can test it, it is already closed.
DECLARE
   v_student_id enrollments.student_id%TYPE := 1050;
   v_course_id  enrollments.course_id%TYPE  := 105;
BEGIN
   DELETE FROM enrollments
    WHERE student_id = v_student_id
      AND course_id  = v_course_id;

   IF SQL%NOTFOUND THEN
      DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' ||
                           v_student_id || ' in course ' || v_course_id);
   ELSE
      DBMS_OUTPUT.PUT_LINE('Enrollment removed');
   END IF;

   ROLLBACK;   -- undo the delete (COMMIT would have saved it permanently)
END;
/


-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE and %ROWTYPE
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: declare an explicit cursor for the 2024-09-01 cohort, one record
-- variable with c_cohort%ROWTYPE, then OPEN, a basic LOOP with FETCH and
-- EXIT WHEN %NOTFOUND, and CLOSE. The count and the GPA total are calculated
-- inside the loop (no AVG function).
DECLARE
   CURSOR c_cohort IS
      SELECT student_id,
             first_name || ' ' || last_name AS full_name,
             email,
             gpa
        FROM students
       WHERE enrollment_date = DATE '2024-09-01'
       ORDER BY gpa DESC;

   v_rec   c_cohort%ROWTYPE;   -- one row of the cursor
   v_count NUMBER := 0;
   v_sum   NUMBER := 0;
BEGIN
   OPEN c_cohort;
   LOOP
      FETCH c_cohort INTO v_rec;
      EXIT WHEN c_cohort%NOTFOUND;          -- stop when there are no more rows

      v_count := v_count + 1;
      v_sum   := v_sum + NVL(v_rec.gpa, 0);
      DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_rec.full_name ||
                           ' (' || v_rec.student_id || ') | ' || v_rec.email ||
                           ' | GPA ' || TO_CHAR(v_rec.gpa, 'FM0.0'));
   END LOOP;
   CLOSE c_cohort;

   IF v_count = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No students in this cohort');
   ELSE
      DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
      DBMS_OUTPUT.PUT_LINE('Cohort average GPA: ' ||
                           TO_CHAR(v_sum / v_count, 'FM0.00'));
   END IF;
EXCEPTION
   WHEN OTHERS THEN
      -- Make sure the cursor is closed if an error happens while it is open
      IF c_cohort%ISOPEN THEN
         CLOSE c_cohort;
      END IF;
      RAISE;
END;
/


-- ===========================================
-- TASK C2: Cursor Attributes: %ISOPEN, %NOTFOUND and %ROWCOUNT
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: a cursor over employees (highest salary first). A small local
-- procedure prints whether the cursor is OPEN or CLOSED. %ROWCOUNT numbers each
-- line and also stops the loop at 5 rows, so no separate counter is needed.
-- %ROWCOUNT after the loop is NOT the number of employees in the table. It only
-- counts the rows fetched so far. We stop after the 5th fetch, so it is 5
-- even though the cursor could return many more employees.
DECLARE
   CURSOR c_emp IS
      SELECT employee_id,
             first_name || ' ' || last_name AS full_name,
             salary
        FROM employees
       ORDER BY salary DESC NULLS LAST;

   v_rec c_emp%ROWTYPE;

   PROCEDURE show_state(p_label VARCHAR2) IS
   BEGIN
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
      EXIT WHEN c_emp%NOTFOUND;             -- no more rows
      DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_rec.full_name ||
                           ' - ' || v_rec.salary);
      EXIT WHEN c_emp%ROWCOUNT = 5;         -- top 5 earners only
   END LOOP;

   DBMS_OUTPUT.PUT_LINE('%ROWCOUNT after loop: ' || c_emp%ROWCOUNT);

   CLOSE c_emp;
   show_state('After CLOSE');
EXCEPTION
   WHEN OTHERS THEN
      IF c_emp%ISOPEN THEN
         CLOSE c_emp;
      END IF;
      RAISE;
END;
/


-- ===========================================
-- TASK D1: Cursor FOR Loop and Cursor with a Parameter (Course Roster)
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: the cursor c_roster takes p_course_id. An outer FOR loop goes
-- through courses 101, 103 and 110, and a cursor FOR loop opens c_roster for
-- each course. Oracle opens, fetches and closes the cursor by itself in a
-- cursor FOR loop. Totals are calculated inside the loop.
DECLARE
   CURSOR c_roster (p_course_id courses.course_id%TYPE) IS
      SELECT s.first_name || ' ' || s.last_name AS full_name,
             e.score,
             e.grade
        FROM enrollments e
        JOIN students s ON s.student_id = e.student_id
       WHERE e.course_id = p_course_id
       ORDER BY e.score DESC NULLS LAST, s.last_name;   -- ungraded last

   v_total  NUMBER;
   v_graded NUMBER;
   v_sum    NUMBER;
BEGIN
   FOR c IN (SELECT course_id, course_name
               FROM courses
              WHERE course_id IN (101, 103, 110)
              ORDER BY course_id) LOOP

      DBMS_OUTPUT.PUT_LINE('=== ' || c.course_name || ' (' || c.course_id || ') ===');
      v_total := 0; v_graded := 0; v_sum := 0;

      FOR r IN c_roster(c.course_id) LOOP
         v_total := v_total + 1;
         IF r.score IS NULL THEN
            DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | Not graded');
         ELSE
            v_graded := v_graded + 1;
            v_sum    := v_sum + r.score;
            DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | ' ||
                                 TO_CHAR(r.score, 'FM990.0') || ' | ' ||
                                 NVL(r.grade, '-'));
         END IF;
      END LOOP;

      IF v_total = 0 THEN
         DBMS_OUTPUT.PUT_LINE('  No students enrolled');
      ELSE
         DBMS_OUTPUT.PUT_LINE('  Students: ' || v_total || ' | Graded: ' || v_graded ||
                              ' | Average: ' ||
                              CASE WHEN v_graded = 0 THEN 'n/a'
                                   ELSE TO_CHAR(v_sum / v_graded, 'FM990.0') END);
      END IF;
   END LOOP;
END;
/


-- ===========================================
-- TASK D2: Cursor FOR Loops with Two Parameters (Staff Above Department Average)
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: an outer cursor FOR loop goes through the departments. For each one
-- we calculate the average salary, then open c_above with two parameters
-- (department and minimum salary = that average) and print the employees who
-- earn more than the average and by how much.
-- A department with no staff has a NULL average, so we print a message.
DECLARE
   CURSOR c_above (p_department  employees.department%TYPE,
                   p_min_salary  NUMBER) IS
      SELECT first_name || ' ' || last_name AS full_name, salary
        FROM employees
       WHERE department = p_department
         AND salary > p_min_salary
       ORDER BY salary DESC;

   v_avg    NUMBER;
   v_listed NUMBER;
   v_total  NUMBER := 0;     -- employees listed across all departments
BEGIN
   FOR d IN (SELECT department_name FROM departments ORDER BY department_name) LOOP
      DBMS_OUTPUT.PUT_LINE('--- ' || d.department_name || ' ---');

      -- AVG returns exactly one row, so SELECT INTO is safe here
      SELECT AVG(salary) INTO v_avg
        FROM employees
       WHERE department = d.department_name;

      IF v_avg IS NULL THEN
         DBMS_OUTPUT.PUT_LINE('  No staff in this department');
      ELSE
         DBMS_OUTPUT.PUT_LINE('  Average salary: ' || TO_CHAR(v_avg, 'FM999,999,990.00'));
         v_listed := 0;

         FOR e IN c_above(d.department_name, v_avg) LOOP
            v_listed := v_listed + 1;
            v_total  := v_total + 1;
            DBMS_OUTPUT.PUT_LINE('  ' || e.full_name || ' | ' ||
               TO_CHAR(e.salary, 'FM999,999,990.00') || ' | +' ||
               TO_CHAR(e.salary - v_avg, 'FM999,999,990.00') || ' above average');
         END LOOP;

         IF v_listed = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  No employees above the average');
         END IF;
      END IF;
   END LOOP;

   DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/


-- ===========================================
-- TASK E1 (run 1: HONOURS): Cursor Variable (SYS_REFCURSOR): One Cursor, Three Reports
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: one SYS_REFCURSOR variable is opened FOR a different query depending
-- on v_report. All queries return the same columns, so one common loop fetches
-- and prints the rows. An unknown report type never opens the cursor.
-- This is run 1 of 4 (v_report = 'HONOURS').
DECLARE
   v_cursor   SYS_REFCURSOR;
   v_report   VARCHAR2(20) := 'HONOURS';
   v_id       students.student_id%TYPE;
   v_name     VARCHAR2(200);
   v_gpa      students.gpa%TYPE;
   v_enrolled students.enrollment_date%TYPE;
BEGIN
   IF UPPER(TRIM(v_report)) = 'HONOURS' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE gpa >= 3.7
          ORDER BY gpa DESC, student_id;

   ELSIF UPPER(TRIM(v_report)) = 'PROBATION' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE gpa < 3.0
          ORDER BY gpa ASC, student_id;

   ELSIF UPPER(TRIM(v_report)) = 'NEW_INTAKE' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE enrollment_date >= DATE '2024-09-01'
          ORDER BY enrollment_date DESC, student_id;

   ELSE
      DBMS_OUTPUT.PUT_LINE('Unknown report type');   -- cursor is not opened
   END IF;

   -- The cursor is open only when one of the three reports was chosen
   IF v_cursor%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE('Report: ' || UPPER(TRIM(v_report)));
      LOOP
         FETCH v_cursor INTO v_id, v_name, v_gpa, v_enrolled;
         EXIT WHEN v_cursor%NOTFOUND;
         DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' ||
                              TO_CHAR(v_gpa, 'FM0.00') || ' | ' ||
                              TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
      END LOOP;
      DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cursor%ROWCOUNT);
      CLOSE v_cursor;
   END IF;
EXCEPTION
   WHEN OTHERS THEN
      IF v_cursor%ISOPEN THEN
         CLOSE v_cursor;
      END IF;
      RAISE;
END;
/


-- ===========================================
-- TASK E1 (run 2: PROBATION): Cursor Variable (SYS_REFCURSOR): One Cursor, Three Reports
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: one SYS_REFCURSOR variable is opened FOR a different query depending
-- on v_report. All queries return the same columns, so one common loop fetches
-- and prints the rows. An unknown report type never opens the cursor.
-- This is run 2 of 4 (v_report = 'PROBATION').
DECLARE
   v_cursor   SYS_REFCURSOR;
   v_report   VARCHAR2(20) := 'PROBATION';
   v_id       students.student_id%TYPE;
   v_name     VARCHAR2(200);
   v_gpa      students.gpa%TYPE;
   v_enrolled students.enrollment_date%TYPE;
BEGIN
   IF UPPER(TRIM(v_report)) = 'HONOURS' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE gpa >= 3.7
          ORDER BY gpa DESC, student_id;

   ELSIF UPPER(TRIM(v_report)) = 'PROBATION' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE gpa < 3.0
          ORDER BY gpa ASC, student_id;

   ELSIF UPPER(TRIM(v_report)) = 'NEW_INTAKE' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE enrollment_date >= DATE '2024-09-01'
          ORDER BY enrollment_date DESC, student_id;

   ELSE
      DBMS_OUTPUT.PUT_LINE('Unknown report type');   -- cursor is not opened
   END IF;

   -- The cursor is open only when one of the three reports was chosen
   IF v_cursor%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE('Report: ' || UPPER(TRIM(v_report)));
      LOOP
         FETCH v_cursor INTO v_id, v_name, v_gpa, v_enrolled;
         EXIT WHEN v_cursor%NOTFOUND;
         DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' ||
                              TO_CHAR(v_gpa, 'FM0.00') || ' | ' ||
                              TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
      END LOOP;
      DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cursor%ROWCOUNT);
      CLOSE v_cursor;
   END IF;
EXCEPTION
   WHEN OTHERS THEN
      IF v_cursor%ISOPEN THEN
         CLOSE v_cursor;
      END IF;
      RAISE;
END;
/


-- ===========================================
-- TASK E1 (run 3: NEW_INTAKE): Cursor Variable (SYS_REFCURSOR): One Cursor, Three Reports
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: one SYS_REFCURSOR variable is opened FOR a different query depending
-- on v_report. All queries return the same columns, so one common loop fetches
-- and prints the rows. An unknown report type never opens the cursor.
-- This is run 3 of 4 (v_report = 'NEW_INTAKE').
DECLARE
   v_cursor   SYS_REFCURSOR;
   v_report   VARCHAR2(20) := 'NEW_INTAKE';
   v_id       students.student_id%TYPE;
   v_name     VARCHAR2(200);
   v_gpa      students.gpa%TYPE;
   v_enrolled students.enrollment_date%TYPE;
BEGIN
   IF UPPER(TRIM(v_report)) = 'HONOURS' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE gpa >= 3.7
          ORDER BY gpa DESC, student_id;

   ELSIF UPPER(TRIM(v_report)) = 'PROBATION' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE gpa < 3.0
          ORDER BY gpa ASC, student_id;

   ELSIF UPPER(TRIM(v_report)) = 'NEW_INTAKE' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE enrollment_date >= DATE '2024-09-01'
          ORDER BY enrollment_date DESC, student_id;

   ELSE
      DBMS_OUTPUT.PUT_LINE('Unknown report type');   -- cursor is not opened
   END IF;

   -- The cursor is open only when one of the three reports was chosen
   IF v_cursor%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE('Report: ' || UPPER(TRIM(v_report)));
      LOOP
         FETCH v_cursor INTO v_id, v_name, v_gpa, v_enrolled;
         EXIT WHEN v_cursor%NOTFOUND;
         DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' ||
                              TO_CHAR(v_gpa, 'FM0.00') || ' | ' ||
                              TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
      END LOOP;
      DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cursor%ROWCOUNT);
      CLOSE v_cursor;
   END IF;
EXCEPTION
   WHEN OTHERS THEN
      IF v_cursor%ISOPEN THEN
         CLOSE v_cursor;
      END IF;
      RAISE;
END;
/


-- ===========================================
-- TASK E1 (run 4: XYZ): Cursor Variable (SYS_REFCURSOR): One Cursor, Three Reports
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: one SYS_REFCURSOR variable is opened FOR a different query depending
-- on v_report. All queries return the same columns, so one common loop fetches
-- and prints the rows. An unknown report type never opens the cursor.
-- This is run 4 of 4 (v_report = 'XYZ').
DECLARE
   v_cursor   SYS_REFCURSOR;
   v_report   VARCHAR2(20) := 'XYZ';
   v_id       students.student_id%TYPE;
   v_name     VARCHAR2(200);
   v_gpa      students.gpa%TYPE;
   v_enrolled students.enrollment_date%TYPE;
BEGIN
   IF UPPER(TRIM(v_report)) = 'HONOURS' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE gpa >= 3.7
          ORDER BY gpa DESC, student_id;

   ELSIF UPPER(TRIM(v_report)) = 'PROBATION' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE gpa < 3.0
          ORDER BY gpa ASC, student_id;

   ELSIF UPPER(TRIM(v_report)) = 'NEW_INTAKE' THEN
      OPEN v_cursor FOR
         SELECT student_id, first_name || ' ' || last_name AS full_name,
                gpa, enrollment_date
           FROM students
          WHERE enrollment_date >= DATE '2024-09-01'
          ORDER BY enrollment_date DESC, student_id;

   ELSE
      DBMS_OUTPUT.PUT_LINE('Unknown report type');   -- cursor is not opened
   END IF;

   -- The cursor is open only when one of the three reports was chosen
   IF v_cursor%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE('Report: ' || UPPER(TRIM(v_report)));
      LOOP
         FETCH v_cursor INTO v_id, v_name, v_gpa, v_enrolled;
         EXIT WHEN v_cursor%NOTFOUND;
         DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' ||
                              TO_CHAR(v_gpa, 'FM0.00') || ' | ' ||
                              TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
      END LOOP;
      DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cursor%ROWCOUNT);
      CLOSE v_cursor;
   END IF;
EXCEPTION
   WHEN OTHERS THEN
      IF v_cursor%ISOPEN THEN
         CLOSE v_cursor;
      END IF;
      RAISE;
END;
/


-- ===========================================
-- TASK F1: FOR UPDATE and WHERE CURRENT OF (Score Curve for Course 101)
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: a cursor over the graded enrollments of course 101 with a score below
-- 80, declared FOR UPDATE OF score, grade. A cursor FOR loop adds 3 points
-- (never above 100), recalculates the letter grade and updates the row that
-- the cursor is currently on with WHERE CURRENT OF.
-- Grade scale: 90+ A, 80-89.99 B, 70-79.99 C, 60-69.99 D, below 60 F.
--
-- What FOR UPDATE protects against: it locks the selected rows so that no other
-- session can change them while we are working on them (no lost updates or
-- conflicting changes). The locks are released when the transaction ends,
-- that is at COMMIT or ROLLBACK (not when the cursor closes).
--
-- The block ends with ROLLBACK so the data stays as in the lab setup. COMMIT
-- would have made the curved scores and grades permanent and released the locks.
DECLARE
   CURSOR c_curve IS
      SELECT student_id, score, grade
        FROM enrollments
       WHERE course_id = 101
         AND score IS NOT NULL
         AND score < 80
       ORDER BY student_id
         FOR UPDATE OF score, grade;

   v_new_score enrollments.score%TYPE;
   v_new_grade enrollments.grade%TYPE;
   v_count     NUMBER := 0;
BEGIN
   FOR r IN c_curve LOOP
      v_new_score := LEAST(r.score + 3, 100);          -- never above 100

      v_new_grade := CASE
                        WHEN v_new_score >= 90 THEN 'A'
                        WHEN v_new_score >= 80 THEN 'B'
                        WHEN v_new_score >= 70 THEN 'C'
                        WHEN v_new_score >= 60 THEN 'D'
                        ELSE 'F'
                     END;

      -- Update the row the cursor is on right now
      UPDATE enrollments
         SET score = v_new_score,
             grade = v_new_grade
       WHERE CURRENT OF c_curve;

      v_count := v_count + 1;
      DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' ||
                           TO_CHAR(r.score, 'FM990.0') || ' (' || NVL(r.grade, '-') ||
                           ') -> ' || TO_CHAR(v_new_score, 'FM990.0') ||
                           ' (' || v_new_grade || ')');
   END LOOP;

   DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);

   ROLLBACK;   -- undo the curve and release the locks (COMMIT would keep it)
EXCEPTION
   WHEN OTHERS THEN
      ROLLBACK;   -- undo any partial changes if something went wrong
      RAISE;
END;
/


-- ===========================================
-- TASK G1: Combined Challenge: Computer Science Course Performance Report
-- Student: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Student: NKURUNZIZA Andy Umberto | ID: 29815
-- ===========================================
-- Approach: an explicit outer cursor (OPEN, FETCH, CLOSE) goes through the
-- Computer Science courses in course_code order. An inner cursor with a
-- parameter (p_course_id) is processed with a cursor FOR loop. Pass 1 collects
-- the counts, minimum, maximum and sum, so we can get the average. Pass 2 lists
-- the students below that average (the average must be known first, which is
-- why two passes are needed). Everything is calculated inside the loops with no
-- separate aggregate query.
DECLARE
   CURSOR c_course IS
      SELECT course_id, course_code, course_name, instructor, max_students
        FROM courses
       WHERE department = 'Computer Science'
       ORDER BY course_code;

   CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
      SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
        FROM enrollments e
        JOIN students s ON s.student_id = e.student_id
       WHERE e.course_id = p_course_id
       ORDER BY s.last_name, s.first_name;

   v_course      c_course%ROWTYPE;
   v_enrolled    NUMBER;
   v_graded      NUMBER;
   v_sum         NUMBER;
   v_min         NUMBER;
   v_max         NUMBER;
   v_avg         NUMBER;
   v_label       VARCHAR2(20);
   v_below       NUMBER;
   v_names       VARCHAR2(4000);

   -- Totals for the final summary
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
      -- Reset the figures for each course
      v_enrolled := 0; v_graded := 0; v_sum := 0;
      v_min := NULL; v_max := NULL; v_avg := NULL;
      v_below := 0; v_names := NULL;

      -- Pass 1: totals, minimum and maximum
      FOR r IN c_enr(v_course.course_id) LOOP
         v_enrolled := v_enrolled + 1;
         IF r.score IS NOT NULL THEN
            v_graded := v_graded + 1;
            v_sum    := v_sum + r.score;
            IF v_min IS NULL OR r.score < v_min THEN v_min := r.score; END IF;
            IF v_max IS NULL OR r.score > v_max THEN v_max := r.score; END IF;
         END IF;
      END LOOP;

      IF v_graded > 0 THEN
         v_avg := v_sum / v_graded;
      END IF;

      v_label := CASE
                    WHEN v_graded = 0 THEN 'No results yet'
                    WHEN v_avg >= 85  THEN 'Strong'
                    WHEN v_avg >= 75  THEN 'Satisfactory'
                    ELSE 'Needs Attention'
                 END;

      -- Pass 2: students scoring below the course average
      IF v_graded > 0 THEN
         FOR r IN c_enr(v_course.course_id) LOOP
            IF r.score IS NOT NULL AND r.score < v_avg THEN
               v_below := v_below + 1;
               v_names := v_names || CASE WHEN v_names IS NULL THEN '' ELSE ', ' END
                                  || r.full_name;
            END IF;
         END LOOP;

         v_total_below := v_total_below + v_below;

         -- Remember the course with the highest average
         IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
            v_best_avg  := v_avg;
            v_best_code := v_course.course_code;
         END IF;
      END IF;

      DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_code || ' - ' ||
                           v_course.course_name);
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
      DBMS_OUTPUT.PUT_LINE('');
   END LOOP;
   CLOSE c_course;

   DBMS_OUTPUT.PUT_LINE('===== SUMMARY =====');
   DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
   DBMS_OUTPUT.PUT_LINE('Highest average: ' ||
                        NVL(v_best_code || ' (' || TO_CHAR(v_best_avg, 'FM990.00') || ')', 'n/a'));
   DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);
EXCEPTION
   WHEN OTHERS THEN
      -- Close the outer cursor if an error happens while it is still open
      IF c_course%ISOPEN THEN
         CLOSE c_course;
      END IF;
      RAISE;
END;
/
