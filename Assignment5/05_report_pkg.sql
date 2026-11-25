-- =====================================================================
-- FILE: 05_report_pkg.sql
-- PACKAGE: report_pkg
-- Purpose: Tuition calculations, student transcripts, and course reports
-- Public:  tuition_for_credits, tuition_for_student, student_transcript,
--  course_report
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

create or replace package report_pkg as
  function tuition_for_credits(p_credits number) return number;

  function tuition_for_student(p_student_id number) return number;

  procedure student_transcript(p_student_id in number);

  procedure course_report(p_department in varchar2 default null);
end report_pkg;
/

create or replace package body report_pkg as
  function tuition_for_credits(p_credits number) return number is
  begin
    return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  end tuition_for_credits;

  function tuition_for_student(p_student_id number) return number is
    v_total_credits number := 0;
  begin
    select nvl(sum(c.credits), 0)
      into v_total_credits
      from enrollments e
      join courses c on c.course_id = e.course_id
     where e.student_id = p_student_id
       and e.status = reg_constants_pkg.c_status_active;

    return tuition_for_credits(v_total_credits);
  end tuition_for_student;

  procedure student_transcript(p_student_id in number) is
    v_student_name  varchar2(200);
    v_gpa           students.gpa%type;
    v_total_credits number := 0;
    v_tuition       number := 0;
  begin
    v_student_name := reg_util_pkg.student_name(p_student_id);

    begin
      select nvl(gpa, 0)
        into v_gpa
        from students
       where student_id = p_student_id;
    exception
      when no_data_found then
        v_gpa := 0;
    end;

    dbms_output.put_line('Student: ' || v_student_name || ' (ID: ' || p_student_id || ')');

    for r in (
      select c.course_code,
             c.course_name,
             c.credits,
             e.score
        from enrollments e
        join courses c on c.course_id = e.course_id
       where e.student_id = p_student_id
       order by c.course_code
    ) loop
      dbms_output.put_line(
        r.course_code || ' | ' ||
        r.course_name || ' | ' ||
        r.credits || ' cr | ' ||
        case
          when r.score is null then 'Not graded | -'
          else to_char(r.score) || ' | ' || nvl(reg_util_pkg.letter_grade(r.score), '-')
        end
      );
      v_total_credits := v_total_credits + nvl(r.credits, 0);
    end loop;

    v_tuition := tuition_for_student(p_student_id);

    dbms_output.put_line('GPA: ' || to_char(v_gpa, 'FM90.00'));
    dbms_output.put_line('Total credits: ' || v_total_credits);
    dbms_output.put_line('Tuition: ' || reg_util_pkg.format_rwf(v_tuition));
  end student_transcript;

  procedure course_report(p_department in varchar2 default null) is
    cursor c_courses is
      select course_id, course_code, course_name, department
        from courses
       where p_department is null or department = p_department
       order by course_code;

    cursor c_enrollments(p_cid number) is
      select score
        from enrollments
       where course_id = p_cid;

    v_course   c_courses%rowtype;
    v_enr      c_enrollments%rowtype;
    v_grade    varchar2(2);
    v_cnt_a    number;
    v_cnt_b    number;
    v_cnt_c    number;
    v_cnt_d    number;
    v_cnt_f    number;
    v_cnt_ungr number;
  begin
    open c_courses;
    loop
      fetch c_courses into v_course;
      exit when c_courses%notfound;

      v_cnt_a    := 0;
      v_cnt_b    := 0;
      v_cnt_c    := 0;
      v_cnt_d    := 0;
      v_cnt_f    := 0;
      v_cnt_ungr := 0;

      open c_enrollments(v_course.course_id);
      loop
        fetch c_enrollments into v_enr;
        exit when c_enrollments%notfound;

        if v_enr.score is null then
          v_cnt_ungr := v_cnt_ungr + 1;
        else
          v_grade := reg_util_pkg.letter_grade(v_enr.score);
          if v_grade = 'A' then
            v_cnt_a := v_cnt_a + 1;
          elsif v_grade = 'B' then
            v_cnt_b := v_cnt_b + 1;
          elsif v_grade = 'C' then
            v_cnt_c := v_cnt_c + 1;
          elsif v_grade = 'D' then
            v_cnt_d := v_cnt_d + 1;
          else
            v_cnt_f := v_cnt_f + 1;
          end if;
        end if;
      end loop;
      close c_enrollments;

      dbms_output.put_line(
        v_course.course_code || ' (' || v_course.course_name || ') - ' ||
        'Seats left: ' || nvl(to_char(reg_util_pkg.seats_left(v_course.course_id)), 'N/A') || ' | ' ||
        'A:' || v_cnt_a || ' B:' || v_cnt_b || ' C:' || v_cnt_c ||
        ' D:' || v_cnt_d || ' F:' || v_cnt_f || ' Ungraded:' || v_cnt_ungr
      );
    end loop;
    close c_courses;
  end course_report;

end report_pkg;
/

select
  s.student_id,
  reg_util_pkg.student_name(s.student_id) as full_name,
  report_pkg.tuition_for_student(s.student_id) as pkg_tuition,
  reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) as formatted_tuition
from students s
where s.student_id between 1001 and 1010
order by s.student_id;

SET SERVEROUTPUT ON;
BEGIN
  report_pkg.student_transcript(1001);
  report_pkg.course_report('Computer Science');
END;
/