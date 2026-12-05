-- =====================================================================
-- 05_report_pkg_audit.sql   (Phase 4)
-- Re-creates report_pkg (Assignment 5) with the new audit_report procedure.
--
-- !! IMPORTANT !! Paste your existing Assignment 5 procedures/functions
-- where marked "ASSIGNMENT 5" (both in the specification and the body),
-- otherwise you will lose them when this script replaces the package.
-- Author : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE report_pkg AS
  -- ASSIGNMENT 5: paste your existing public declarations here
  -- (e.g. PROCEDURE course_roster(...); PROCEDURE student_transcript(...);)

  -- NEW (Phase 4)
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
  -- ASSIGNMENT 5: paste your existing procedure/function bodies here

  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    -- Outer cursor: distinct enrollments with audit rows since p_since.
    -- Names come from STUDENTS/COURSES using ids stored in the audit table,
    -- so deleted enrollments are still reported.
    CURSOR c_enrollments IS
      SELECT DISTINCT a.enrollment_id,
             s.first_name || ' ' || s.last_name AS student_name,
             c.course_code
      FROM   enrollment_audit a
      JOIN   students s ON s.student_id = a.student_id
      JOIN   courses  c ON c.course_id  = a.course_id
      WHERE  a.changed_at >= p_since
      ORDER  BY a.enrollment_id;

    -- Inner cursor with a parameter: audit rows in the order they happened
    CURSOR c_changes(p_enrollment_id NUMBER) IS
      SELECT *
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at   >= p_since
      ORDER  BY changed_at, audit_id;

    v_enr    c_enrollments%ROWTYPE;
    v_ins    PLS_INTEGER := 0;
    v_upd    PLS_INTEGER := 0;
    v_del    PLS_INTEGER := 0;
    v_line   VARCHAR2(400);

    FUNCTION sc(p_n NUMBER) RETURN VARCHAR2 IS
    BEGIN
      RETURN NVL(TO_CHAR(p_n, 'FM990.0'), '-');
    END sc;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('=== AUDIT REPORT since '
                         || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' ===');
    OPEN c_enrollments;
    LOOP
      FETCH c_enrollments INTO v_enr;
      EXIT WHEN c_enrollments%NOTFOUND;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                           || v_enr.student_name || ' | ' || v_enr.course_code);

      FOR r IN c_changes(v_enr.enrollment_id) LOOP
        v_line := r.action
                  || ' | score ' || sc(r.old_score) || ' -> ' || sc(r.new_score)
                  || ' | grade ' || NVL(r.old_grade, '-') || ' -> ' || NVL(r.new_grade, '-');
        -- show the status only when it matters (insert, delete or changed)
        IF r.action IN ('I', 'D')
           OR DECODE(r.old_status, r.new_status, 1, 0) = 0 THEN
          v_line := v_line || ' | status ' || NVL(r.old_status, '-')
                            || ' -> ' || NVL(r.new_status, '-');
        END IF;
        v_line := v_line || ' | by ' || r.changed_by
                         || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS');
        DBMS_OUTPUT.PUT_LINE('  ' || v_line);

        v_ins := v_ins + CASE r.action WHEN 'I' THEN 1 ELSE 0 END;
        v_upd := v_upd + CASE r.action WHEN 'U' THEN 1 ELSE 0 END;
        v_del := v_del + CASE r.action WHEN 'D' THEN 1 ELSE 0 END;
      END LOOP;
    END LOOP;
    CLOSE c_enrollments;

    DBMS_OUTPUT.PUT_LINE('Total reported: inserts = ' || v_ins
                         || ', updates = ' || v_upd || ', deletes = ' || v_del);
  END audit_report;
END report_pkg;
/
SHOW ERRORS PACKAGE report_pkg
SHOW ERRORS PACKAGE BODY report_pkg
