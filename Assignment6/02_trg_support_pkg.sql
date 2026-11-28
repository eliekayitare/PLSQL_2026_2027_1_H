-- =====================================================================
-- FILE: 02_trg_support_pkg.sql
-- PACKAGE: trg_support_pkg
-- PURPOSE: Phase 1 - Centralized error codes, raise_error, and maintenance
--          mode for Registrar triggers (R1-R11)
-- PUBLIC: c_err_invalid_student, c_err_student_not_active, c_err_course_full,
--         c_err_invalid_score, c_err_grade_change, c_err_course_in_use,
--         c_err_capacity_too_low, c_err_maintenance_mode, c_err_gpa_too_low,
--         raise_error, set_maintenance_mode, is_maintenance_mode
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

create or replace package trg_support_pkg as
  c_err_invalid_student    constant pls_integer := -20101;
  c_err_student_not_active constant pls_integer := -20102;
  c_err_course_full        constant pls_integer := -20103;
  c_err_invalid_score      constant pls_integer := -20104;
  c_err_grade_change       constant pls_integer := -20105;
  c_err_course_in_use      constant pls_integer := -20106;
  c_err_capacity_too_low   constant pls_integer := -20107;
  c_err_maintenance_mode   constant pls_integer := -20108;
  c_err_gpa_too_low        constant pls_integer := -20109;

  procedure raise_error(
    p_code   in pls_integer,
    p_detail in varchar2 default null
  );

  procedure set_maintenance_mode(p_on in boolean);

  function is_maintenance_mode return boolean;
end trg_support_pkg;
/

create or replace package body trg_support_pkg as

  g_maintenance_mode boolean := false;

  /* Routine: get_error_text (private) | Params: p_code IN | Purpose: Map code to standard prefix */
  function get_error_text(p_code in pls_integer) return varchar2 is
  begin
    case p_code
      when c_err_invalid_student    then return 'Invalid student data';
      when c_err_student_not_active then return 'Student is not active';
      when c_err_course_full        then return 'Course is full';
      when c_err_invalid_score      then return 'Invalid score';
      when c_err_grade_change       then return 'Grade cannot be changed directly';
      when c_err_course_in_use      then return 'Course still has enrollments';
      when c_err_capacity_too_low   then return 'Capacity too low for active enrollments';
      when c_err_maintenance_mode   then return 'Maintenance mode is active';
      when c_err_gpa_too_low        then return 'GPA too low for 500-level course';
      else                               return 'Registrar validation error';
    end case;
  end get_error_text;

  /* Routine: raise_error | Params: p_code IN, p_detail IN | Purpose: Raise formatted app error */
  procedure raise_error(
    p_code   in pls_integer,
    p_detail in varchar2 default null
  ) is
    v_msg varchar2(500);
  begin
    v_msg := get_error_text(p_code);
    if p_detail is not null then
      v_msg := v_msg || ': ' || p_detail;
    end if;
    raise_application_error(p_code, v_msg);
  end raise_error;

  /* Routine: set_maintenance_mode | Params: p_on IN | Rules: R10 */
  procedure set_maintenance_mode(p_on in boolean) is
  begin
    g_maintenance_mode := nvl(p_on, false);
  end set_maintenance_mode;

  /* Routine: is_maintenance_mode | Params: none | Rules: R10 */
  function is_maintenance_mode return boolean is
  begin
    return g_maintenance_mode;
  end is_maintenance_mode;

end trg_support_pkg;
/

-- Phase 1 verification block (before writing triggers)
set serveroutput on;
begin
  begin
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
  exception
    when others then
      dbms_output.put_line('Test 1 SQLCODE=' || sqlcode || ' | ' || sqlerrm);
  end;

  begin
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, 'CS501 requires 3.00');
  exception
    when others then
      dbms_output.put_line('Test 2 SQLCODE=' || sqlcode || ' | ' || sqlerrm);
  end;

  dbms_output.put_line('round_score(87.3) = ' || reg_util_pkg.round_score(87.3));
  dbms_output.put_line('letter_grade(87.5) = ' || reg_util_pkg.letter_grade(87.5));

  trg_support_pkg.set_maintenance_mode(true);
  dbms_output.put_line(
    'maintenance_mode(on) = ' ||
    case when trg_support_pkg.is_maintenance_mode then 'TRUE' else 'FALSE' end
  );
  trg_support_pkg.set_maintenance_mode(false);
  dbms_output.put_line(
    'maintenance_mode(off) = ' ||
    case when trg_support_pkg.is_maintenance_mode then 'TRUE' else 'FALSE' end
  );
end;
/


