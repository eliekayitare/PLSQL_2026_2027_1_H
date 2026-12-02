-- ===========================================
-- FILE   : 03_validation_triggers.sql  (Phase 2)
-- Author : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================

--1
-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace trigger trg_students_validate
before insert or update
on students
for each row
begin
if :new.first_name is not null then
:new.first_name:=initcap(trim(:new.first_name));
end if;

if :new.last_name is not null then
:new.last_name:=initcap(trim(:new.last_name));
end if;
if :new.email is not null then
:new.email :=initcap(trim(:new.email));
end if;

if :new.status is null or trim(:new.status) is null then
:new.status:='Active';
else
:new.status:=initcap(trim(:new.status));
end if;

if :new.email is null or instr(:new.email,'@')=0 or
instr(:new.email,'.',instr(:new.email,'@'))=0 or
:new.email like '%%' then
raise_application_error (-20101,'Invalid email address: '||nvl(:new.email,'Null'));
end if;
if :new.status not in ('Active','Inactive','Graduated','Suspended') then
raise_application_error(-20101,'Invalid student status: '||:new.status);
end if;

end;
/

--2
-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace trigger trg_enrollments_before_insert 
before insert
on enrollments 
for each row
declare
v_student_status students.status%type;
v_student_gpa students.gpa%type;
v_course_code courses.course_code%type;
v_course_num number;

begin
if :new.enrollment_date is null then
:new.enrollment_date :=SYSDATE;
end if;
if :new.status is null then
:new.status:='Active';
end if;

select status,gpa into v_student_status,v_student_gpa
from students 
where student_id=:new.student_id;

select course_code
    into v_course_code
    from courses
   where course_id = :new.course_id;

if v_student_status!='Active' then
raise_application_error(-20102,'Studnts is not active '||v_student_status);
end if;
v_course_num := to_number(regexp_substr(v_course_code, '[0-9]+'));
  if v_course_num between 500 and 599 and (v_student_gpa is null or v_student_gpa < 3) then
    raise_application_error(-20109, 'GPA below 3.0 for 500-level course ' || v_course_code);
end if;
end;
/

--3
-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace trigger trg_enrollments_score
before insert or update of score, grade
on enrollments
for each row
begin
  -- Reject updating grade without updating score (-20105)
  if updating('GRADE') and not updating('SCORE') then
    if (:new.grade is null and :old.grade is not null)
       or (:new.grade is not null and :old.grade is null)
       or (:new.grade != :old.grade) then
      raise_application_error(-20105, 'Grade cannot be changed without changing score.');
    end if;
  end if;

  -- Validate, round score, and derive letter grade on INSERT or when SCORE is updated
  if inserting or updating('SCORE') then
    if :new.score is null then
      :new.grade := null;
    else
      if :new.score < 0 or :new.score > 100 then
        raise_application_error(-20104, 'Invalid score: ' || :new.score);
      end if;

      :new.score := reg_util_pkg.round_score(:new.score);
      :new.grade := reg_util_pkg.letter_grade(:new.score);
    end if;
  end if;
end;
/

--4
-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace trigger trg_courses_protect
before delete or update of max_students
on courses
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
      raise_application_error(
        -20106,
        'Cannot delete course ' || :old.course_id || ' because it has ' || v_cnt || ' enrollment(s).'
      );
    end if;
  end if;

  if updating('MAX_STUDENTS') then
    select count(*)
      into v_cnt
      from enrollments
     where course_id = :new.course_id
       and status = 'Active';

    if :new.max_students is null or :new.max_students < v_cnt then
      raise_application_error(
        -20107,
        'max_students (' || nvl(to_char(:new.max_students), 'NULL') ||
        ') cannot be less than current Active enrollments (' || v_cnt || ').'
      );
    end if;
  end if;
end;
/

