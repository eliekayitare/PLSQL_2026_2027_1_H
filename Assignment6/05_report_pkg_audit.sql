-- ============================================================
-- FILE    : 05_report_pkg_audit.sql               (Phase 4)
-- PHASE   : 4 - Audit report
-- ============================================================
-- PACKAGE : report_pkg   (Assignment 5 version + audit_report)
-- Purpose : the read-only face of the module: tuition for the
--           Finance Office, a student transcript, a course
--           report (R6, R10) and, new in Assignment 6, the
--           report of the ENROLLMENT_AUDIT trail (R7)
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report, audit_report
-- Private : print_line, dashes (layout helpers only)
-- Depends : reg_constants_pkg (rate, statuses),
--           reg_util_pkg      (names, grades, seats, money),
--           ENROLLMENT_AUDIT  (written by trg_enrollments_audit)
-- Note    : nothing here changes data. No COMMIT anywhere.
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET LINESIZE 200
SET PAGESIZE 200

CREATE OR REPLACE PACKAGE report_pkg AS

   FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;

   FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;

   PROCEDURE student_transcript(p_student_id IN NUMBER);

   PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

   PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/
SHOW ERRORS PACKAGE report_pkg

CREATE OR REPLACE PACKAGE BODY report_pkg AS

   -- --------------------------------------------------------
   -- PROCEDURE: print_line / dashes                 (private)
   -- Purpose  : keep the layout of the reports in one place
   -- Private  : pure presentation, no business meaning
   -- --------------------------------------------------------
   PROCEDURE print_line(p_text IN VARCHAR2) IS
   BEGIN
      DBMS_OUTPUT.PUT_LINE(p_text);
   END print_line;

   FUNCTION dashes(p_width IN NUMBER DEFAULT 78) RETURN VARCHAR2 IS
   BEGIN
      RETURN RPAD('-', p_width, '-');
   END dashes;

   -- --------------------------------------------------------
   -- FUNCTION : tuition_for_credits
   -- Purpose  : apply the rate constant to a number of credits
   -- Params   : p_credits IN
   -- Returns  : credits * rate, 0 for NULL credits
   -- Rules    : R10, rate from reg_constants_pkg
   -- --------------------------------------------------------
   FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
   BEGIN
      RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
   END tuition_for_credits;

   -- --------------------------------------------------------
   -- FUNCTION : tuition_for_student
   -- Purpose  : what one student owes
   -- Params   : p_student_id IN
   -- Returns  : tuition over the student's Active enrollments,
   --            0 when there are none
   -- Rules    : R10; it CALLS tuition_for_credits so the rate is
   --            applied in exactly one place
   -- --------------------------------------------------------
   FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
      l_credits NUMBER;
   BEGIN
      SELECT NVL(SUM(c.credits), 0)
        INTO l_credits
        FROM enrollments e
             JOIN courses c ON c.course_id = e.course_id
       WHERE e.student_id = p_student_id
         AND e.status     = reg_constants_pkg.c_enrollment_active;

      RETURN tuition_for_credits(l_credits);
   END tuition_for_student;

   -- --------------------------------------------------------
   -- PROCEDURE: student_transcript
   -- Purpose  : one line per course, then GPA, credits, tuition
   -- Params   : p_student_id IN
   -- Rules    : R6 through reg_util_pkg.letter_grade,
   --            R10 through tuition_for_student
   -- Cursor   : cursor FOR loop over the student's enrollments
   -- --------------------------------------------------------
   PROCEDURE student_transcript(p_student_id IN NUMBER) IS

      CURSOR c_enrollments IS
         SELECT c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.status
           FROM enrollments e
                JOIN courses c ON c.course_id = e.course_id
          WHERE e.student_id = p_student_id
          ORDER BY c.course_code;

      l_exists        PLS_INTEGER;
      l_gpa           students.gpa%TYPE;
      l_status        students.status%TYPE;
      l_rows          PLS_INTEGER := 0;
      l_total_credits NUMBER      := 0;
      l_active_credits NUMBER     := 0;
   BEGIN
      SELECT COUNT(*) INTO l_exists
        FROM students WHERE student_id = p_student_id;

      IF l_exists = 0 THEN
         print_line('No student with id ' || p_student_id || '.');
         RETURN;
      END IF;

      SELECT gpa, status
        INTO l_gpa, l_status
        FROM students
       WHERE student_id = p_student_id;

      print_line(dashes);
      print_line('TRANSCRIPT - ' || reg_util_pkg.student_name(p_student_id)
                 || '  (id ' || p_student_id || ', ' || l_status || ')');
      print_line(dashes);
      print_line(RPAD('CODE', 10) || RPAD('COURSE', 32)
                 || LPAD('CR', 3) || LPAD('SCORE', 12)
                 || LPAD('GRADE', 7));
      print_line(dashes);

      FOR r IN c_enrollments LOOP
         l_rows          := l_rows + 1;
         l_total_credits := l_total_credits + NVL(r.credits, 0);

         IF r.status = reg_constants_pkg.c_enrollment_active THEN
            l_active_credits := l_active_credits + NVL(r.credits, 0);
         END IF;

         print_line(RPAD(r.course_code, 10)
                    || RPAD(SUBSTR(r.course_name, 1, 31), 32)
                    || LPAD(NVL(TO_CHAR(r.credits), '-'), 3)
                    || LPAD(CASE
                               WHEN r.score IS NULL THEN 'Not graded'
                               ELSE TRIM(TO_CHAR(r.score, 'FM9990.0'))
                            END, 12)
                    || LPAD(NVL(reg_util_pkg.letter_grade(r.score), '-'), 7));
      END LOOP;

      IF l_rows = 0 THEN
         print_line('(this student has no enrollments)');
      END IF;

      print_line(dashes);
      print_line('GPA                    : '
                 || NVL(TO_CHAR(l_gpa, 'FM90.00'), 'not calculated'));
      print_line('Courses on record      : ' || l_rows);
      print_line('Total credits          : ' || l_total_credits);
      print_line('Credits billed (Active): ' || l_active_credits);
      print_line('Tuition                : '
                 || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
      print_line(dashes);
   END student_transcript;

   -- --------------------------------------------------------
   -- PROCEDURE: course_report
   -- Purpose  : per course: seats left and the grade spread
   -- Params   : p_department IN - one department, or NULL for all
   -- Rules    : R3 through reg_util_pkg.seats_left,
   --            R6 through reg_util_pkg.letter_grade
   -- Cursors  : explicit OUTER cursor (OPEN / FETCH / CLOSE)
   --            over the courses, parameterised INNER cursor
   --            over each course's enrollments
   -- --------------------------------------------------------
   PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS

      -- outer cursor, driven by OPEN / FETCH / CLOSE
      CURSOR c_courses(p_dept VARCHAR2) IS
         SELECT course_id, course_code, course_name, credits,
                max_students, semester, department
           FROM courses
          WHERE p_dept IS NULL
             OR UPPER(TRIM(department)) = UPPER(TRIM(p_dept))
          ORDER BY department, course_code;

      -- inner cursor, one parameter: the course it belongs to
      CURSOR c_enrollments(p_course_id NUMBER) IS
         SELECT score, status
           FROM enrollments
          WHERE course_id = p_course_id;

      r_course  c_courses%ROWTYPE;
      r_enr     c_enrollments%ROWTYPE;

      l_courses   PLS_INTEGER := 0;
      l_a         PLS_INTEGER;
      l_b         PLS_INTEGER;
      l_c         PLS_INTEGER;
      l_d         PLS_INTEGER;
      l_f         PLS_INTEGER;
      l_ungraded  PLS_INTEGER;
      l_active    PLS_INTEGER;
      l_total     PLS_INTEGER;
      l_grade     VARCHAR2(2);
   BEGIN
      print_line(dashes);
      print_line('COURSE REPORT - '
                 || NVL(p_department, 'ALL DEPARTMENTS'));
      print_line(dashes);

      OPEN c_courses(p_department);

      LOOP
         FETCH c_courses INTO r_course;
         EXIT WHEN c_courses%NOTFOUND;

         l_courses := l_courses + 1;

         -- reset the tally for this course
         l_a := 0; l_b := 0; l_c := 0; l_d := 0; l_f := 0;
         l_ungraded := 0; l_active := 0; l_total := 0;

         OPEN c_enrollments(r_course.course_id);
         LOOP
            FETCH c_enrollments INTO r_enr;
            EXIT WHEN c_enrollments%NOTFOUND;

            l_total := l_total + 1;

            IF r_enr.status = reg_constants_pkg.c_enrollment_active THEN
               l_active := l_active + 1;
            END IF;

            -- R6 applied through the shared helper, never re-typed
            l_grade := reg_util_pkg.letter_grade(r_enr.score);

            CASE l_grade
               WHEN 'A' THEN l_a := l_a + 1;
               WHEN 'B' THEN l_b := l_b + 1;
               WHEN 'C' THEN l_c := l_c + 1;
               WHEN 'D' THEN l_d := l_d + 1;
               WHEN 'F' THEN l_f := l_f + 1;
               ELSE          l_ungraded := l_ungraded + 1;  -- NULL score
            END CASE;
         END LOOP;
         CLOSE c_enrollments;

         print_line(' ');
         print_line(r_course.course_code || ' - ' || r_course.course_name
                    || '  [' || r_course.department || ', '
                    || r_course.semester || ']');
         print_line('   credits ' || r_course.credits
                    || ' | capacity ' || r_course.max_students
                    || ' | active ' || l_active
                    || ' | seats left '
                    || NVL(TO_CHAR(reg_util_pkg.seats_left(r_course.course_id)),
                           'n/a'));
         print_line('   enrollments ' || l_total
                    || ' | A=' || l_a || ' B=' || l_b || ' C=' || l_c
                    || ' D=' || l_d || ' F=' || l_f
                    || ' | ungraded ' || l_ungraded);
         print_line('   tuition per student '
                    || reg_util_pkg.format_rwf(
                          tuition_for_credits(r_course.credits)));
      END LOOP;

      CLOSE c_courses;

      print_line(' ');
      print_line(dashes);

      IF l_courses = 0 THEN
         print_line('No course found for department '
                    || NVL(p_department, '(all)') || '.');
      ELSE
         print_line('Courses reported: ' || l_courses);
      END IF;

      print_line(dashes);
   EXCEPTION
      WHEN OTHERS THEN
         -- never leave a cursor open behind us
         IF c_enrollments%ISOPEN THEN CLOSE c_enrollments; END IF;
         IF c_courses%ISOPEN    THEN CLOSE c_courses;    END IF;
         RAISE;
   END course_report;

   -- --------------------------------------------------------
   -- PROCEDURE: audit_report                       (new in A6)
   -- Purpose  : print every change recorded in ENROLLMENT_AUDIT
   --            since p_since, grouped by enrollment, then the
   --            number of inserts, updates and deletes
   -- Params   : p_since IN - start time, default today 00:00
   -- Rules    : R7 (reads the audit trail)
   -- Cursors  : explicit OUTER cursor (OPEN / FETCH / CLOSE) over
   --            the distinct audited enrollments; INNER cursor
   --            with a parameter, cursor FOR loop, over the audit
   --            rows of one enrollment in the order they happened
   -- --------------------------------------------------------
   PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS

      CURSOR c_audited(cp_since TIMESTAMP) IS
         SELECT a.enrollment_id,
                MIN(a.student_id) AS student_id,
                MIN(c.course_code) AS course_code
           FROM enrollment_audit a
                LEFT JOIN courses c ON c.course_id = a.course_id
          WHERE a.changed_at >= cp_since
          GROUP BY a.enrollment_id
          ORDER BY a.enrollment_id;

      CURSOR c_changes(p_enrollment_id NUMBER, cp_since TIMESTAMP) IS
         SELECT action, old_status, new_status, old_score, new_score,
                old_grade, new_grade, changed_by, changed_at
           FROM enrollment_audit
          WHERE enrollment_id = p_enrollment_id
            AND changed_at   >= cp_since
          ORDER BY changed_at, audit_id;

      r_enr        c_audited%ROWTYPE;
      l_line       VARCHAR2(400);
      l_inserts    PLS_INTEGER := 0;
      l_updates    PLS_INTEGER := 0;
      l_deletes    PLS_INTEGER := 0;
      l_enrollments PLS_INTEGER := 0;

      -- show a value or '-' for NULL
      FUNCTION v(p_text VARCHAR2) RETURN VARCHAR2 IS
      BEGIN
         RETURN NVL(p_text, '-');
      END v;
   BEGIN
      print_line(dashes);
      print_line('AUDIT REPORT - changes since '
                 || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
      print_line(dashes);

      OPEN c_audited(p_since);
      LOOP
         FETCH c_audited INTO r_enr;
         EXIT WHEN c_audited%NOTFOUND;

         l_enrollments := l_enrollments + 1;
         print_line('Enrollment ' || r_enr.enrollment_id
                    || ' | ' || reg_util_pkg.student_name(r_enr.student_id)
                    || ' | ' || v(r_enr.course_code));

         FOR r IN c_changes(r_enr.enrollment_id, p_since) LOOP
            -- count the action with a CASE
            CASE r.action
               WHEN 'I' THEN l_inserts := l_inserts + 1;
               WHEN 'U' THEN l_updates := l_updates + 1;
               WHEN 'D' THEN l_deletes := l_deletes + 1;
               ELSE NULL;   -- the CHECK constraint allows only I, U, D
            END CASE;

            l_line := '  ' || r.action;
            -- status only when it is part of the change
            IF r.action <> 'U' OR NVL(r.old_status, '~') <> NVL(r.new_status, '~') THEN
               l_line := l_line || ' | status ' || v(r.old_status)
                                || ' -> ' || v(r.new_status);
            END IF;
            l_line := l_line
                      || ' | score ' || v(TO_CHAR(r.old_score, 'FM990.0'))
                      || ' -> '      || v(TO_CHAR(r.new_score, 'FM990.0'))
                      || ' | grade ' || v(r.old_grade)
                      || ' -> '      || v(r.new_grade)
                      || ' | by '    || r.changed_by
                      || ' at '      || TO_CHAR(r.changed_at, 'HH24:MI:SS');
            print_line(l_line);
         END LOOP;
      END LOOP;
      CLOSE c_audited;

      print_line(dashes);
      IF l_enrollments = 0 THEN
         print_line('No audited changes since '
                    || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || '.');
      END IF;
      print_line('Enrollments reported: ' || l_enrollments);
      print_line('Inserts: ' || l_inserts || ' | Updates: ' || l_updates
                 || ' | Deletes: ' || l_deletes);
      print_line(dashes);
   EXCEPTION
      WHEN OTHERS THEN
         IF c_audited%ISOPEN THEN CLOSE c_audited; END IF;
         RAISE;
   END audit_report;

END report_pkg;
/
SHOW ERRORS PACKAGE BODY report_pkg

PROMPT
PROMPT ===== Demo: one audited change, reported, then rolled back =====
VARIABLE v_since VARCHAR2(30)
BEGIN
   :v_since := TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS.FF6');
END;
/
-- enrollment 16 (Henry Moore, CS101) has score 78.5 stored as grade B;
-- touching the score lets the trigger correct the grade to C
UPDATE enrollments SET score = score WHERE enrollment_id = 16;

BEGIN
   report_pkg.audit_report(TO_TIMESTAMP(:v_since, 'YYYY-MM-DD HH24:MI:SS.FF6'));
END;
/
ROLLBACK;
