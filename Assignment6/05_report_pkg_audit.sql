-- =====================================================================
-- file: 05_report_pkg_audit.sql
-- purpose: phase 4 - add audit_report to report_pkg (r7)
-- author: mugisha adore christian | id: 28859
-- =====================================================================

create or replace package report_pkg as
  function tuition_for_credits(p_credits number) return number;

  function tuition_for_student(p_student_id number) return number;

  procedure student_transcript(p_student_id in number);

  procedure course_report(p_department in varchar2 default null);

  procedure audit_report(p_since in timestamp default trunc(systimestamp));
end report_pkg;
/

create or replace package body report_pkg as

-- routine: tuition_for_credits, params: p_credits for rules: r10
  function tuition_for_credits(p_credits number) return number is
  begin
    return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  end tuition_for_credits;

-- routine: tuition_for_student, params: p_student_id for rules: r1, r10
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

-- routine: student_transcript, params: p_student_id for rules: r6, r10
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

-- routine: course_report, params: p_department with default null for rules: r3, r6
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

-- routine: audit_report, params: p_since with default trunc(systimestamp) for rules: r7
  procedure audit_report(p_since in timestamp default trunc(systimestamp)) is
    cursor c_enrollments is
      select distinct a.enrollment_id,
                      a.student_id,
                      a.course_id
        from enrollment_audit a
       where a.changed_at >= p_since
       order by a.enrollment_id;

    cursor c_changes(p_enr_id number) is
      select action,
             old_status,
             new_status,
             old_score,
             new_score,
             old_grade,
             new_grade,
             changed_by,
             changed_at
        from enrollment_audit
       where enrollment_id = p_enr_id
         and changed_at >= p_since
       order by audit_id;

    v_enr         c_enrollments%rowtype;
    v_course_code courses.course_code%type;
    v_ins_cnt     number := 0;
    v_upd_cnt     number := 0;
    v_del_cnt     number := 0;
    v_detail      varchar2(300);
  begin
    open c_enrollments;
    loop
      fetch c_enrollments into v_enr;
      exit when c_enrollments%notfound;

      begin
        select course_code
          into v_course_code
          from courses
         where course_id = v_enr.course_id;
      exception
        when no_data_found then
          v_course_code := 'Course ' || v_enr.course_id;
      end;

      dbms_output.put_line(
        'Enrollment ' || v_enr.enrollment_id || ' | ' ||
        reg_util_pkg.student_name(v_enr.student_id) || ' | ' ||
        v_course_code
      );

      for chg in c_changes(v_enr.enrollment_id) loop
        case chg.action
          when 'I' then v_ins_cnt := v_ins_cnt + 1;
          when 'U' then v_upd_cnt := v_upd_cnt + 1;
          when 'D' then v_del_cnt := v_del_cnt + 1;
          else null;
        end case;

        v_detail := '';
        if chg.action = 'I' then
          v_detail := 'status ' || nvl(chg.new_status, 'NULL') ||
                      case when chg.new_score is not null then ' score ' || chg.new_score else '' end ||
                      case when chg.new_grade is not null then ' grade ' || chg.new_grade else '' end;
        elsif chg.action = 'D' then
          v_detail := 'status ' || nvl(chg.old_status, 'NULL') ||
                      case when chg.old_score is not null then ' score ' || chg.old_score else '' end ||
                      case when chg.old_grade is not null then ' grade ' || chg.old_grade else '' end;
        else
          if nvl(chg.old_status, 'X') <> nvl(chg.new_status, 'X') then
            v_detail := v_detail || 'status ' || nvl(chg.old_status, 'NULL') || ' -> ' || nvl(chg.new_status, 'NULL') || ' ';
          end if;
          if nvl(chg.old_score, -1) <> nvl(chg.new_score, -1) or chg.action = 'U' then
            v_detail := v_detail || 'score ' || nvl(to_char(chg.old_score), 'NULL') || ' -> ' || nvl(to_char(chg.new_score), 'NULL') || ' ';
          end if;
          if nvl(chg.old_grade, 'X') <> nvl(chg.new_grade, 'X') or chg.action = 'U' then
            v_detail := v_detail || 'grade ' || nvl(chg.old_grade, 'NULL') || ' -> ' || nvl(chg.new_grade, 'NULL');
          end if;
        end if;

        dbms_output.put_line(
          '  ' || chg.action || ' ' || trim(v_detail) ||
          ' | by ' || chg.changed_by ||
          ' at ' || to_char(chg.changed_at, 'HH24:MI:SS')
        );
      end loop;
    end loop;
    close c_enrollments;

    dbms_output.put_line(
      'Summary: ' || v_ins_cnt || ' insert(s), ' ||
      v_upd_cnt || ' update(s), ' ||
      v_del_cnt || ' delete(s).'
    );
  end audit_report;

end report_pkg;
/


