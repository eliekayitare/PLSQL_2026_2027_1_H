-- Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
CREATE OR REPLACE PACKAGE trg_support_pkg AS
 c_err_invalid_student CONSTANT PLS_INTEGER := -20101;
 c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
 c_err_course_full CONSTANT PLS_INTEGER := -20103;
 c_err_invalid_score CONSTANT PLS_INTEGER := -20104;
 c_err_grade_change CONSTANT PLS_INTEGER := -20105;
 c_err_course_in_use CONSTANT PLS_INTEGER := -20106;
 c_err_capacity_too_low CONSTANT PLS_INTEGER := -20107;
 c_err_maintenance_mode CONSTANT PLS_INTEGER := -20108;
 c_err_gpa_too_low CONSTANT PLS_INTEGER := -20109;
 PROCEDURE raise_error(p_code IN PLS_INTEGER,p_detail IN VARCHAR2 DEFAULT NULL);
 PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
 FUNCTION is_maintenance_mode RETURN BOOLEAN;
END;
/
CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS
 v_mode BOOLEAN := FALSE;
 FUNCTION error_text(p_code PLS_INTEGER) RETURN VARCHAR2 IS BEGIN RETURN CASE p_code
 WHEN c_err_invalid_student THEN 'Invalid student'
 WHEN c_err_student_not_active THEN 'Student not active'
 WHEN c_err_course_full THEN 'Course is full'
 WHEN c_err_invalid_score THEN 'Invalid score'
 WHEN c_err_grade_change THEN 'Grade cannot be changed alone'
 WHEN c_err_course_in_use THEN 'Course in use'
 WHEN c_err_capacity_too_low THEN 'Capacity too low'
 WHEN c_err_maintenance_mode THEN 'Maintenance mode'
 WHEN c_err_gpa_too_low THEN 'GPA too low'
 ELSE 'Registrar error' END; END;
 PROCEDURE raise_error(p_code IN PLS_INTEGER,p_detail IN VARCHAR2 DEFAULT NULL) IS BEGIN RAISE_APPLICATION_ERROR(p_code,error_text(p_code)||CASE WHEN p_detail IS NOT NULL THEN ': '||p_detail END); END;
 PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS BEGIN v_mode:=p_on; END;
 FUNCTION is_maintenance_mode RETURN BOOLEAN IS BEGIN RETURN v_mode; END;
END;
/
SHOW ERRORS
BEGIN
 BEGIN trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,'Test'); EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE=trg_support_pkg.c_err_invalid_student THEN 'PASS ' ELSE 'FAIL ' END||SQLCODE||' '||SQLERRM); END;
 BEGIN trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,'Test'); EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE=trg_support_pkg.c_err_student_not_active THEN 'PASS ' ELSE 'FAIL ' END||SQLCODE||' '||SQLERRM); END;
 DBMS_OUTPUT.PUT_LINE(reg_util_pkg.letter_grade(87.5)||' '||reg_util_pkg.round_score(87.3));
END;
/

