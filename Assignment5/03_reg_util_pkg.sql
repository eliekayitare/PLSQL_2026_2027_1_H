-- =====================================================================
-- FILE: 03_reg_util_pkg.sql
-- PACKAGE: reg_util_pkg
-- Purpose: Shared read-only helper functions and overloaded utilities
-- Public:  letter_grade, round_score, student_name (2 versions),
--  seats_left (2 versions), format_rwf
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

create or replace package reg_util_pkg as

  function letter_grade(p_score number) return varchar2;
  function round_score(p_score number) return number;
  function student_name(p_student_id number) return varchar2;
  function student_name(p_first_name varchar2, p_last_name varchar2) return varchar2;
  function seats_left(p_course_id number) return number;
  function seats_left(p_course_code varchar2) return number;
  function format_rwf(p_amount number) return varchar2;
end reg_util_pkg;
/

create or replace package body reg_util_pkg as

  function letter_grade(p_score number) return varchar2 is
  begin
    if p_score is null then
      return null;
    elsif p_score >= reg_constants_pkg.c_grade_a then
      return 'A';
    elsif p_score >= reg_constants_pkg.c_grade_b then
      return 'B';
    elsif p_score >= reg_constants_pkg.c_grade_c then
      return 'C';
    elsif p_score >= reg_constants_pkg.c_grade_d then
      return 'D';
    else
      return 'F';
    end if;
  end letter_grade;

  function round_score(p_score number) return number is
  begin
    if p_score is null then
      return null;
    end if;
    return round(p_score / reg_constants_pkg.c_rounding_step) * reg_constants_pkg.c_rounding_step;
  end round_score;

  function student_name(p_student_id number) return varchar2 is
    v_name varchar2(200);
  begin
    select first_name || ' ' || last_name
      into v_name
      from students
     where student_id = p_student_id;
    return v_name;
  exception
    when no_data_found then
      return 'Unknown student';
  end student_name;

  function student_name(p_first_name varchar2, p_last_name varchar2) return varchar2 is
  begin
    return initcap(trim(p_first_name)) || ' ' || initcap(trim(p_last_name));
  end student_name;

  function seats_left(p_course_id number) return number is
    v_max   courses.max_students%type;
    v_taken number;
  begin
    select max_students
      into v_max
      from courses
     where course_id = p_course_id;

    select count(*)
      into v_taken
      from enrollments
     where course_id = p_course_id
       and status = reg_constants_pkg.c_status_active;

    return v_max - v_taken;
  exception
    when no_data_found then
      return null;
  end seats_left;

  function seats_left(p_course_code varchar2) return number is
    v_id courses.course_id%type;
  begin
    select course_id
      into v_id
      from courses
     where course_code = p_course_code;
    return seats_left(v_id);
  exception
    when no_data_found then
      return null;
  end seats_left;

  function format_rwf(p_amount number) return varchar2 is
  begin
    if p_amount is null then
      return null;
    end if;
    return 'RWF ' || to_char(round(p_amount), 'FM999,999,999,999');
  end format_rwf;

end reg_util_pkg;
/

select
  reg_util_pkg.student_name(s.student_id) as name_by_id,
  reg_util_pkg.student_name(s.first_name, s.last_name) as name_by_parts,
  c.course_code,
  e.score,
  reg_util_pkg.round_score(e.score) as rounded,
  reg_util_pkg.letter_grade(reg_util_pkg.round_score(e.score)) as grade,
  reg_util_pkg.seats_left(c.course_id) as seats_by_id,
  reg_util_pkg.seats_left(c.course_code) as seats_by_code,
  reg_util_pkg.format_rwf(c.credits * 150000) as tuition
from enrollments e
join students s on s.student_id = e.student_id
join courses c on c.course_id = e.course_id
where rownum <= 5;

-- Oracle matches calls by parameter count and types; two single-NUMBER versions clash because Oracle cannot tell them apart.