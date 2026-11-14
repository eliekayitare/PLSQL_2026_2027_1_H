-- ===========================================
-- script: 01_setup_and_baseline.sql
-- purpose: creates registrar_log table, sequence,
-- and provides baseline sql queries.
-- author: mugisha adore christian  id: 28859
-- ===========================================

-- create the sequence starting at 1
create sequence registrar_log_seq
    start with 1
    increment by 1;

create table registrar_log (
    log_id      number primary key,
    action      varchar2(30) not null
                check (action in ('enroll', 'enroll_rejected', 'score', 'score_rejected', 'gpa_update')),
    student_id  number,
    course_id   number,
    details     varchar2(400),
    logged_by   varchar2(30) default user,
    logged_at   date default sysdate
);

--capacity overview:

select
    c.course_code,
    c.course_name,
    c.max_students,
    count(case when e.status = 'active' then 1 end) as active_enrollments,
    c.max_students - count(case when e.status = 'active' then 1 end) as seats_left,
    round((count(case when e.status = 'active' then 1 end) / nullif(c.max_students, 0)) * 100, 1) as fill_rate_percent
from courses c
left join enrollments e on c.course_id = e.course_id
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate_percent desc;

-- gpa check:

select
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa as stored_gpa,
    least(round(avg(e.score)/25, 2), 4) as calculated_gpa
from students s
join enrollments e on e.student_id = s.student_id
where e.score is not null
group by
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa
having abs(s.gpa - least(round(avg(e.score)/25, 2), 4)) > 0.5;

-- waiting for grades:

select
    s.student_id,
    s.first_name,
    s.last_name,
    (
        select count(*)
        from enrollments e
        where e.student_id = s.student_id
        and e.score is null
    ) as ungraded_count
from students s
where s.student_id in (
    select student_id
    from enrollments
    where score is null
);

