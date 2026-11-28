-- =====================================================================
-- FILE: 03_validation_triggers.sql
-- PURPOSE: Phase 2 - Row-level BEFORE validation triggers (R1-R3, R5-R6, R9, R11)
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT OR UPDATE
-- Rules   : R1
-- Author : Mugisha Adore Christian | ID: 28859
-- ===========================================
create or replace trigger trg_students_validate
before insert or update on students
for each row
declare
  v_at_pos  pls_integer;
  v_dot_pos pls_integer;
begin
  -- to trim and format first and last names in proper case
  if :new.first_name is not null then
    :new.first_name := initcap(trim(:new.first_name));
  end if;

  if :new.last_name is not null then
    :new.last_name := initcap(trim(:new.last_name));
  end if;

  -- to store e-mail trimmed and in lower case; require '@' and a '.' after it
  if :new.email is not null then
    :new.email := lower(trim(:new.email));
  end if;

  v_at_pos  := instr(nvl(:new.email, ''), '@');
  v_dot_pos := instr(nvl(:new.email, ''), '.', v_at_pos + 1);

  if v_at_pos <= 1 or v_dot_pos <= v_at_pos + 1 or v_dot_pos = length(:new.email) then
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_invalid_student,
      'Invalid e-mail format: ' || nvl(:new.email, 'NULL')
    );
  end if;

  -- setting Default missing status to 'Active' and validate allowed values
  if :new.status is null then
    :new.status := reg_constants_pkg.c_status_active;
  end if;

  if :new.status not in ('Active', 'Inactive', 'Suspended', 'Graduated') then
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_invalid_student,
      'Invalid student status: ' || :new.status
    );
  end if;
end;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT
-- Rules   : R2, R3, R11
-- Author : Mugisha Adore Christian | ID: 28859
-- ===========================================
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
  v_student_status students.status%type;
  v_student_gpa    students.gpa%type;
  v_course_code    courses.course_code%type;
begin
  -- R2: Default missing enrollment_date and status
  if :new.enrollment_date is null then
    :new.enrollment_date := trunc(sysdate);
  end if;

  if :new.status is null then
    :new.status := reg_constants_pkg.c_status_active;
  end if;

  -- R3: Only Active students may be enrolled
  begin
    select status, nvl(gpa, 0)
      into v_student_status, v_student_gpa
      from students
     where student_id = :new.student_id;

    if v_student_status <> reg_constants_pkg.c_status_active then
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_student_not_active,
        'Student ' || :new.student_id || ' has status ' || v_student_status
      );
    end if;
  exception
    when no_data_found then
      null; -- Foreign key handles unknown student_id
  end;

  -- R11: 500-level courses require a GPA of at least 3.0
  begin
    select course_code
      into v_course_code
      from courses
     where course_id = :new.course_id;

    if v_course_code like '%5__' and v_student_gpa < reg_constants_pkg.c_gpa_min_500 then
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_gpa_too_low,
        v_course_code || ' requires GPA >= ' ||
        to_char(reg_constants_pkg.c_gpa_min_500, 'FM90.00') ||
        ' (student GPA is ' || to_char(v_student_gpa, 'FM90.00') || ')'
      );
    end if;
  exception
    when no_data_found then
      null; -- Foreign key handles unknown course_id
  end;
end;
/

-- =====================================================================
-- TRIGGER: trg_enrollments_score
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT OR UPDATE OF score, grade
-- Rules  : R5, R6
-- Author : Mugisha Adore Christian | ID: 28859
-- =====================================================================
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
begin
  -- R6: Grade cannot be changed on its own without changing score
  if updating('GRADE') and not updating('SCORE') then
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_grade_change,
      'Enrollment ' || :old.enrollment_id || ' grade cannot be modified directly'
    );
  end if;

  -- R5: Score must be between 0 and 100, rounded to 0.5, and grade derived from score
  if :new.score is null then
    :new.grade := null;
  else
    if :new.score < reg_constants_pkg.c_score_min or :new.score > reg_constants_pkg.c_score_max then
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_invalid_score,
        'Score ' || :new.score || ' is outside ' ||
        reg_constants_pkg.c_score_min || ' to ' || reg_constants_pkg.c_score_max
      );
    end if;

    :new.score := reg_util_pkg.round_score(:new.score);
    :new.grade := reg_util_pkg.letter_grade(:new.score);
  end if;
end;
/

-- =====================================================================
-- TRIGGER: trg_courses_protect
-- Table  : COURSES
-- Timing : BEFORE  Level: ROW
-- Events : DELETE OR UPDATE OF max_students
-- Rules  : R9
-- Author : Mugisha Adore Christian | ID: 28859
-- =====================================================================
create or replace trigger trg_courses_protect
before delete or update of max_students on courses
for each row
declare
  v_cnt number;
begin
  if deleting then
    select count(*)
      into v_cnt
      from enrollments
     where course_id = :old.course_id;

    if v_cnt > 0 then
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_in_use,
        :old.course_code || ' still has ' || v_cnt || ' enrollment(s)'
      );
    end if;
  elsif updating('MAX_STUDENTS') then
    select count(*)
      into v_cnt
      from enrollments
     where course_id = :old.course_id
       and status = reg_constants_pkg.c_status_active;

    if :new.max_students < v_cnt then
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_capacity_too_low,
        :old.course_code || ' has ' || v_cnt || ' Active enrollment(s); cannot set max_students to ' || :new.max_students
      );
    end if;
  end if;
end;
/


