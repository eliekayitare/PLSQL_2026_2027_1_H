-- =====================================================================
-- Assignment 6 | Phase 4 : report_pkg with audit_report
-- Author : [kibibi consolee] | ID: [20251SEN208]
--
-- IMPORTANT: this script re-creates report_pkg. Before running it, copy
-- your Assignment 5 report_pkg procedures/functions into the two places
-- marked  >>> PASTE A5 ... <<<  (specification AND body), otherwise
-- they will be lost when the package is replaced.
-- =====================================================================
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE report_pkg AS
  -- >>> PASTE A5 SPECIFICATION ITEMS HERE <<<

  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  -- >>> PASTE A5 BODY ITEMS HERE <<<

  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    -- outer cursor: one row per enrollment that has audit rows since p_since
    CURSOR c_enr IS
      SELECT a.enrollment_id,
             MAX(a.student_id) AS student_id,
             MAX(a.course_id)  AS course_id
      FROM   enrollment_audit a
      WHERE  a.changed_at >= p_since
      GROUP BY a.enrollment_id
      ORDER BY a.enrollment_id;

    -- inner cursor with parameter: the audit rows of one enrollment, in order
    CURSOR c_aud(p_enrollment_id NUMBER) IS
      SELECT a.audit_id, a.action,
             a.old_score, a.new_score, a.old_grade, a.new_grade,
             a.changed_by, a.changed_at
      FROM   enrollment_audit a
      WHERE  a.enrollment_id = p_enrollment_id
      AND    a.changed_at   >= p_since
      ORDER BY a.audit_id;

    v_enr     c_enr%ROWTYPE;
    v_student VARCHAR2(100);
    v_course  courses.course_code%TYPE;
    v_ins     PLS_INTEGER := 0;
    v_upd     PLS_INTEGER := 0;
    v_del     PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Audit report since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' ===');

    OPEN c_enr;
    LOOP
      FETCH c_enr INTO v_enr;
      EXIT WHEN c_enr%NOTFOUND;

      -- names come from the live tables (student/course are never deleted with enrollments)
      BEGIN
        SELECT s.first_name || ' ' || s.last_name INTO v_student
        FROM   students s WHERE s.student_id = v_enr.student_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_student := '(unknown student)';
      END;
      BEGIN
        SELECT c.course_code INTO v_course
        FROM   courses c WHERE c.course_id = v_enr.course_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_course := '(unknown course)';
      END;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | ' || v_student || ' | ' || v_course);

      FOR r IN c_aud(v_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || r.action ||
          ' | score ' || NVL(TO_CHAR(r.old_score), '-') || ' -> ' || NVL(TO_CHAR(r.new_score), '-') ||
          ' | grade ' || NVL(r.old_grade, '-')          || ' -> ' || NVL(r.new_grade, '-') ||
          ' | by ' || r.changed_by || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS'));

        v_ins := v_ins + CASE WHEN r.action = 'I' THEN 1 ELSE 0 END;
        v_upd := v_upd + CASE WHEN r.action = 'U' THEN 1 ELSE 0 END;
        v_del := v_del + CASE WHEN r.action = 'D' THEN 1 ELSE 0 END;
      END LOOP;
    END LOOP;
    CLOSE c_enr;

    DBMS_OUTPUT.PUT_LINE('Totals: inserts = ' || v_ins || ', updates = ' || v_upd ||
                         ', deletes = ' || v_del);
  END audit_report;

END report_pkg;
/
SHOW ERRORS

-- quick manual test (nothing has been audited yet, so totals should be 0)
EXEC report_pkg.audit_report;