-- =====================================================
-- script: 03_procedures.sql
-- purpose: implements core database procedures.
-- author: mugisha adore christian  id: 28859
-- =====================================================

-- 2.1: pr_log_action (rule r8)
create or replace procedure pr_log_action (
    p_action     in varchar2,
    p_student_id in number,
    p_course_id  in number default null,
    p_details    in varchar2 default null
) is
begin
    insert into registrar_log (
        log_id, action, student_id, course_id, details
    ) values (
        registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details
    );
end;
/

-- 2.2: pr_round_score (rule r5)
create or replace procedure pr_round_score (
    p_score in out number
) is
begin
    if p_score is not null then
        p_score := round(p_score * 2) / 2;
    end if;
end;
/

-- 2.3: pr_enroll_student
create or replace procedure pr_enroll_student (
    p_student_id in number,
    p_course_id  in number,
    p_message    out varchar2
) is
    v_check varchar2(100);
    v_name  varchar2(100);
    v_code  courses.course_code%type;
begin
    v_check := fn_can_enroll(p_student_id, p_course_id);

    if v_check = 'ok' then
        insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
        values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, 'active');

        v_name := fn_student_name(p_student_id);
        select course_code into v_code from courses where course_id = p_course_id;

        pr_log_action('enroll', p_student_id, p_course_id, 'enrolled in ' || v_code);
        p_message := 'enrolled: ' || v_name || ' in ' || v_code;
    else
        pr_log_action('enroll_rejected', p_student_id, p_course_id, v_check);
        p_message := 'rejected: ' || v_check;
    end if;
end;
/

-- 2.4: pr_record_score (rules r5, r6)
create or replace procedure pr_record_score (
    p_enrollment_id in number,
    p_score         in number,
    p_message       out varchar2
) is
    v_rounded_score number := p_score;
    v_grade         varchar2(2);
    v_student_id    number;
    v_course_id     number;
    v_old_score     number;
begin
    if p_score < 0 or p_score > 100 then
        begin
            select student_id, course_id, score into v_student_id, v_course_id, v_old_score
            from enrollments where enrollment_id = p_enrollment_id;
        exception when no_data_found then
            v_student_id := null;
            v_course_id := null;
        end;

        pr_log_action('score_rejected', v_student_id, v_course_id, 'score ' || p_score || ' out of bounds.');
        p_message := 'rejected, score unchanged';
        return;
    end if;

    pr_round_score(v_rounded_score);
    v_grade := fn_letter_grade(v_rounded_score);

    begin
        select student_id, course_id, score into v_student_id, v_course_id, v_old_score
        from enrollments where enrollment_id = p_enrollment_id;
    exception when no_data_found then
        null;
    end;

    update enrollments
    set score = v_rounded_score,
        grade = v_grade
    where enrollment_id = p_enrollment_id;

    if sql%rowcount = 0 then
        pr_log_action('score_rejected', null, null, 'enrollment id ' || p_enrollment_id || ' not found.');
        p_message := 'rejected, enrollment not found';
    else
        pr_log_action('score', v_student_id, v_course_id, 'score updated from ' || nvl(to_char(v_old_score), 'none') || ' to ' || v_rounded_score || ' (' || v_grade || ')');
        p_message := 'score saved: ' || v_rounded_score || ' (' || v_grade || ')';
    end if;
end;
/

-- 2.5: pr_recalculate_gpa (rule r7)
create or replace procedure pr_recalculate_gpa (
    p_student_id in number,
    p_old_gpa    out number,
    p_new_gpa    out number
) is
    v_avg   number;
    v_curr  students.gpa%type;
begin
    select nvl(gpa, 0) into v_curr from students where student_id = p_student_id;
    p_old_gpa := v_curr;

    v_avg := fn_student_average(p_student_id);

    if v_avg is null then
        p_new_gpa := v_curr;
        return;
    end if;

    p_new_gpa := round(least(v_avg / 25, 4.00), 2);

    if p_new_gpa != v_curr then
        update students
        set gpa = p_new_gpa
        where student_id = p_student_id;

        pr_log_action('gpa_update', p_student_id, null, 'gpa changed from ' || v_curr || ' to ' || p_new_gpa);
    end if;
end;
/


-- proceduer_test query:
set serveroutput on;

declare
    v_test_score number := 87.3;
    v_msg varchar2(200);
    v_old_gpa number;
    v_new_gpa number;
begin
    dbms_output.put_line('--- testing pr_round_score ---');
    dbms_output.put_line('before rounding: ' || v_test_score);
    pr_round_score(v_test_score);
    dbms_output.put_line('after rounding: ' || v_test_score);

    dbms_output.put_line('--- testing pr_enroll_student ---');
    pr_enroll_student(1001, 101, v_msg);
    dbms_output.put_line(v_msg);

    dbms_output.put_line('--- testing pr_recalculate_gpa ---');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    dbms_output.put_line('student 1001 gpa: ' || v_old_gpa || ' -> ' || v_new_gpa);

    rollback;
end;
/

