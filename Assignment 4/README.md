How the module is organized

- Phase 0: 01_setup_and_baseline.sql — creates REGISTRAR_LOG and REGISTRAR_LOG_SEQ and performs the baseline queries.
- Phase 1: 02_functions.sql — contains fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, and fn_can_enroll.
- Phase 2: 03_procedures.sql — contains pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, and pr_recalculate_gpa.
- Phase 3: 04_batch_and_reports.sql — contains pr_recalculate_all_gpas and pr_course_report.
- Phase 4: 05_registration_day_test.sql — performs T1–T15 as one transaction and ends with ROLLBACK.
- The procedures reuse the functions and other procedures rather than duplicating their logic. For example, pr_enroll_student uses fn_can_enroll, pr_record_score uses pr_round_score and fn_letter_grade, and pr_recalculate_gpa uses fn_student_average.

Design decisions I made

- fn_can_enroll returns VARCHAR2 rather than BOOLEAN because the function must communicate specific reasons such as STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND, ALREADY ENROLLED, COURSE FULL, GPA TOO LOW, or OK. A Boolean would only provide TRUE or FALSE.
- VARCHAR2 also allows the function to be called and displayed from SQL, whereas a PL/SQL BOOLEAN is not used as a normal SQL return/display datatype.
- %TYPE is used for parameters and variables that represent database columns.
- OUT parameters are used when procedures need to return values such as messages, old/new GPA, or changed/unchanged counts.
- IN OUT is used for pr_round_score because the procedure receives a score, modifies it, and returns the rounded value through the same parameter.
- pr_log_action centralizes logging so the other procedures do not duplicate logging code.
- No COMMIT or ROLLBACK is placed inside the stored procedures. The caller controls the transaction, which allows the Phase 4 test to undo its changes.

Lessons I learnt from the assignment

- How standalone PL/SQL functions and procedures are created and called
- how IN, OUT, and IN OUT parameters work
- how functions can be called from SQL
- Using cursor FOR loops
- using explicit cursors
- using parameterized cursors
- how %TYPE keeps variables and parameters consistent with table columns
- how SQL%ROWCOUNT can be used to determine whether an update affected a row
- how cursor FOR loops and explicit/parameterized cursors are used in Phase 3


Challenges I faced

- Getting a procedure to compile successfully
- Working out how T1–T15 are executed from the Phase 4 script
- T10: the expected wording was “Rejected, score unchanged,” while the actual message was Rejected: score must be between 0 and 100.
- T12: the expected GPA transition was 3.80 -> 3.57, while the actual output was old GPA=3.54, new GPA=3.57.
- T13: the expected transition was 2.80 -> 3.05, while the actual output was old GPA=2.8, new GPA=3.5.
- T15: the expected final enrollment count was 75, while the actual output was 70 enrollments.
