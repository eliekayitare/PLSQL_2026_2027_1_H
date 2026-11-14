-- =====================================================
--  script: 02_functions.sql
--  purpose: implements helper functions (fn_letter_grade,
--    fn_student_name, fn_seats_left,
--    fn_student_average, fn_can_enroll).
--  author: mugisha adore christian id: 28859
-- =====================================================

-- 1. fn_letter_grade
create or replace function fn_letter_grade (
    p_score in number
) return varchar2 is
begin
    if p_score is null then
        return null;
    elsif p_score >= 90 then
        return 'a';
    elsif p_score >= 80 then
        return 'b';
    elsif p_score >= 70 then
        return 'c';
    elsif p_score >= 60 then
        return 'd';
    else
        return 'f';
    end if;
end;
/

-- 2. fn_student_name
create or replace function fn_student_name (
    p_student_id in number
) return varchar2 is
    v_name varchar2(100);
begin
    select first_name || ' ' || last_name into v_name
    from students
    where student_id = p_student_id;

    return v_name;
exception
    when no_data_found then
        return 'unknown student';
end;
/

-- 3. fn_seats_left
create or replace function fn_seats_left (
    p_course_id in number
) return number is
    v_max   courses.max_students%type;
    v_active number;
begin
    select max_students into v_max
    from courses
    where course_id = p_course_id;

    select count(*) into v_active
    from enrollments
    where course_id = p_course_id
      and status = 'active';

    return v_max - v_active;
exception
    when no_data_found then
        return null;
end;
/

-- 4. fn_student_average
create or replace function fn_student_average (
    p_student_id in number
) return number is
    v_avg number;
begin
    select round(avg(score), 2) into v_avg
    from enrollments
    where student_id = p_student_id
      and score is not null;

    return v_avg;
end;
/

-- 5. fn_can_enroll
create or replace function fn_can_enroll (
    p_student_id in number,
    p_course_id  in number
) return varchar2 is
    v_count   number;
    v_status  students.status%type;
    v_gpa     students.gpa%type;
    v_code    courses.course_code%type;
    v_seats   number;
    v_level   char(1);
begin
    select count(*) into v_count
    from students
    where student_id = p_student_id;

    if v_count = 0 then
        return 'student not found';
    end if;

    select status, nvl(gpa, 0) into v_status, v_gpa
    from students
    where student_id = p_student_id;

    if v_status != 'active' then
        return 'student not active';
    end if;

    select count(*) into v_count
    from courses
    where course_id = p_course_id;

    if v_count = 0 then
        return 'course not found';
    end if;

    select course_code into v_code
    from courses
    where course_id = p_course_id;

    select count(*) into v_count
    from enrollments
    where student_id = p_student_id
      and course_id  = p_course_id
      and status     = 'active';

    if v_count > 0 then
        return 'already enrolled';
    end if;

    v_seats := fn_seats_left(p_course_id);

    if v_seats is not null and v_seats <= 0 then
        return 'course full';
    end if;

    v_level := substr(v_code, 3, 1);

    if v_level = '5' then
        if v_gpa < 3.0 then
            return 'gpa too low';
        end if;
    end if;

    return 'ok';
end;
/

-- query to test functions:
select
    e.enrollment_id,
    e.student_id,
    fn_student_name(e.student_id) as student_name,
    c.course_code,
    e.score,
    fn_letter_grade(e.score) as letter_grade,
    fn_seats_left(e.course_id) as seats_left,
    fn_student_average(e.student_id) as student_average,
    fn_can_enroll(e.student_id, 110) as can_enroll
from enrollments e
join courses c on c.course_id = e.course_id
where e.student_id between 1001 and 1005
order by e.student_id, c.course_code;

