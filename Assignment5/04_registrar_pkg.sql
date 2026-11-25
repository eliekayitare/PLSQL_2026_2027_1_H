-- =====================================================================
-- FILE: 04_registrar_pkg.sql
-- PURPOSE: Phase 3 - Enrollment, scores, GPA, and session state
-- PACKAGE: registrar_pkg
-- Purpose: Enrollment, scores, GPA, and session summary (R1-R9)
-- Public:  enroll_student (by course_id; by course_code), record_score,
--  recalculate_gpa, print_session_summary, reset_session
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

create or replace package registrar_pkg as

  procedure enroll_student(
    p_student_id in number,
    p_course_id  in number,
    p_message    out varchar2
  );

  procedure enroll_student(
    p_student_id  in number,
    p_course_code in varchar2,
    p_message     out varchar2
  );

  procedure record_score(
    p_enrollment_id in number,
    p_score         in number,
    p_message       out varchar2
  );

  procedure recalculate_gpa(
    p_student_id in number,
    p_old_gpa    out number,
    p_new_gpa    out number
  );

  procedure print_session_summary;

  procedure reset_session;
end registrar_pkg;
/

create or replace package body registrar_pkg as

  -- Private session state
  g_started_at         timestamp;
  g_semester           varchar2(50);
  g_enrolled_cnt       number := 0;
  g_rejected_cnt       number := 0;
  g_scores_saved_cnt   number := 0;
  g_scores_rej_cnt     number := 0;
  g_gpa_updated_cnt    number := 0;

  -- Forward declaration for private eligibility check
  function can_enroll(
    p_student_id in number,
    p_course_id  in number
  ) return varchar2;

  procedure log_action(
    p_action     in varchar2,
    p_student_id in number,
    p_course_id  in number,
    p_details    in varchar2
  ) is
  begin
    insert into registrar_log (
      log_id, action, student_id, course_id, details, logged_by, logged_at
    ) values (
      registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details, user, sysdate
    );
  end log_action;

  function can_enroll(
    p_student_id in number,
    p_course_id  in number
  ) return varchar2 is
    v_status      students.status%type;
    v_gpa         students.gpa%type;
    v_course_code courses.course_code%type;
    v_dup_cnt     number;
    v_seats       number;
  begin
    begin
      select status, nvl(gpa, 0)
        into v_status, v_gpa
        from students
       where student_id = p_student_id;
    exception
      when no_data_found then
        return 'STUDENT NOT FOUND';
    end;

    if v_status <> reg_constants_pkg.c_status_active then
      return 'STUDENT NOT ACTIVE';
    end if;

    begin
      select course_code
        into v_course_code
        from courses
       where course_id = p_course_id;
    exception
      when no_data_found then
        return 'COURSE NOT FOUND';
    end;

    select count(*)
      into v_dup_cnt
      from enrollments
     where student_id = p_student_id
       and course_id = p_course_id;

    if v_dup_cnt > 0 then
      return 'ALREADY ENROLLED';
    end if;

    v_seats := reg_util_pkg.seats_left(p_course_id);
    if v_seats is null or v_seats <= 0 then
      return 'COURSE FULL';
    end if;

    if v_course_code like '___5%' then
      if v_gpa < reg_constants_pkg.c_gpa_min_500 then
        return 'GPA TOO LOW';
      end if;
    end if;

    return 'OK';
  end can_enroll;

  procedure enroll_student(
    p_student_id in number,
    p_course_id  in number,
    p_message    out varchar2
  ) is
    v_check       varchar2(50);
    v_name        varchar2(200);
    v_course_code courses.course_code%type;
    v_next_id     number;
  begin
    v_check := can_enroll(p_student_id, p_course_id);

    if v_check = 'OK' then
      select nvl(max(enrollment_id), 0) + 1
        into v_next_id
        from enrollments;

      insert into enrollments (
        enrollment_id, student_id, course_id, status
      ) values (
        v_next_id, p_student_id, p_course_id, reg_constants_pkg.c_status_active
      );

      v_name := reg_util_pkg.student_name(p_student_id);
      select course_code
        into v_course_code
        from courses
       where course_id = p_course_id;

      p_message := 'Enrolled: ' || v_name || ' in ' || v_course_code || ' (' || g_semester || ')';
      g_enrolled_cnt := g_enrolled_cnt + 1;

      log_action(
        reg_constants_pkg.c_action_enroll,
        p_student_id,
        p_course_id,
        p_message
      );
    else
      p_message := 'Rejected: ' || v_check;
      g_rejected_cnt := g_rejected_cnt + 1;

      log_action(
        reg_constants_pkg.c_action_enroll_reject,
        p_student_id,
        p_course_id,
        p_message
      );
    end if;
  end enroll_student;

  procedure enroll_student(
    p_student_id  in number,
    p_course_code in varchar2,
    p_message     out varchar2
  ) is
    v_course_id courses.course_id%type;
  begin
    select course_id
      into v_course_id
      from courses
     where course_code = p_course_code;

    enroll_student(p_student_id, v_course_id, p_message);
  exception
    when no_data_found then
      p_message := 'Rejected: COURSE NOT FOUND';
      g_rejected_cnt := g_rejected_cnt + 1;

      log_action(
        reg_constants_pkg.c_action_enroll_reject,
        p_student_id,
        null,
        p_message
      );
  end enroll_student;

  procedure record_score(
    p_enrollment_id in number,
    p_score         in number,
    p_message       out varchar2
  ) is
    v_student_id number;
    v_course_id  number;
    v_rounded    number;
    v_grade      varchar2(2);
  begin
    begin
      select student_id, course_id
        into v_student_id, v_course_id
        from enrollments
       where enrollment_id = p_enrollment_id;
    exception
      when no_data_found then
        p_message := 'rejected, score unchanged';
        g_scores_rej_cnt := g_scores_rej_cnt + 1;
        log_action(
          reg_constants_pkg.c_action_score_reject,
          null,
          null,
          'rejected, score unchanged (enrollment ' || p_enrollment_id || ' not found)'
        );
        return;
    end;

    if p_score is null
       or p_score < reg_constants_pkg.c_score_min
       or p_score > reg_constants_pkg.c_score_max then
      p_message := 'rejected, score unchanged';
      g_scores_rej_cnt := g_scores_rej_cnt + 1;

      log_action(
        reg_constants_pkg.c_action_score_reject,
        v_student_id,
        v_course_id,
        p_message || ' (score=' || nvl(to_char(p_score), 'NULL') || ')'
      );
      return;
    end if;

    v_rounded := reg_util_pkg.round_score(p_score);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);

    update enrollments
       set score = v_rounded
     where enrollment_id = p_enrollment_id;

    p_message := 'Score saved: ' || to_char(v_rounded, 'FM990.0') || ' (' || v_grade || ')';
    g_scores_saved_cnt := g_scores_saved_cnt + 1;

    log_action(
      reg_constants_pkg.c_action_score,
      v_student_id,
      v_course_id,
      p_message
    );
  end record_score;

  procedure recalculate_gpa(
    p_student_id in number,
    p_old_gpa    out number,
    p_new_gpa    out number
  ) is
    v_avg_score number;
  begin
    select nvl(gpa, 0)
      into p_old_gpa
      from students
     where student_id = p_student_id;

    select avg(score)
      into v_avg_score
      from enrollments
     where student_id = p_student_id
       and score is not null;

    if v_avg_score is null then
      p_new_gpa := p_old_gpa;
    else
      p_new_gpa := least(
        round(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2),
        reg_constants_pkg.c_gpa_max
      );
    end if;

    update students
       set gpa = p_new_gpa
     where student_id = p_student_id;

    g_gpa_updated_cnt := g_gpa_updated_cnt + 1;

    log_action(
      reg_constants_pkg.c_action_gpa_update,
      p_student_id,
      null,
      'GPA ' || to_char(p_old_gpa, 'FM90.00') || ' -> ' || to_char(p_new_gpa, 'FM90.00')
    );
  end recalculate_gpa;

  procedure print_session_summary is
  begin
    dbms_output.put_line('Session started: ' || to_char(g_started_at, 'YYYY-MM-DD HH24:MI:SS'));
    dbms_output.put_line(
      'Enrolled ' || g_enrolled_cnt ||
      ', Rejected ' || g_rejected_cnt ||
      ', Scores saved ' || g_scores_saved_cnt ||
      ', Scores rejected ' || g_scores_rej_cnt ||
      ', GPA updates ' || g_gpa_updated_cnt
    );
  end print_session_summary;

  procedure reset_session is
  begin
    g_enrolled_cnt     := 0;
    g_rejected_cnt     := 0;
    g_scores_saved_cnt := 0;
    g_scores_rej_cnt   := 0;
    g_gpa_updated_cnt  := 0;
  end reset_session;

begin
  g_started_at := systimestamp;

  begin
    select semester
      into g_semester
      from courses
     where semester is not null
       and rownum = 1;
  exception
    when no_data_found then
      g_semester := 'Current';
  end;

  dbms_output.put_line('registrar_pkg loaded for ' || g_semester);
end registrar_pkg;
/


-- SET SERVEROUTPUT ON;

-- BEGIN
--   registrar_pkg.print_session_summary;
-- END;
-- /

