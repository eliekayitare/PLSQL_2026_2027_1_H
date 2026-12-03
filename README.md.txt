UMUHOZA KAYITARE KETTIA 
28754
README FILE 
ASSIGNMENT 5
1. reg_constants_pkg (Phase 1): the single source of fixed values
This package holds constants grade limits (90/80/70/60), the score range (0-100), the rounding step (0.5), the GPA divisor (25) and maximum (4), the 500-level GPA minimum (3.0), the tuition rate (RWF 150,000), the status value 'Active', and the five log action names. Other packages read it  as `reg_constants_pkg.c_gpa_divisor`, 
2. reg_util_pkg (Phase 2): shared read-only functions
This package has seven public functions,and none of them can change data as required so they can use sql muri assignment, `letter_grade` converts a score to A-F (R6), `round_score` rounds to the nearest 0.5 (R5)
The big issue for me was understanding the Overloading part which if also had more time would have understood and did more research about it.

3. registrar_pkg (Phase 3): enrollment, scores and GPA
enroll_student (two versions, by ID or by course code). The course-code version finds the ID and calls the ID version, so the enrollment logic exists once. 
record_scorerejects scores outside 0-100, rounds the score to 0.5, sets the letter grade, updates the enrollment, and logs the change.
recalculate_gpa computes average score / 25, capped at 4.00, only when at least one course is graded (R7). It updates the GPA only when the value changes and logs the change.
Session state: five private counters (enrolled, enrollments rejected, scores saved, scores rejected, GPA updates). Every public procedure updates the right one. `print_session_summary` prints them with the session start time, and `reset_session` sets them to zero.
Initialization section: runs once per session, when the package is first used. It records the start time (SYSTIMESTAMP), reads the semester from COURSES, and prints 'registrar_pkg loaded for [semester]'.
No COMMIT or ROLLBACK anywhere (R9): the caller decides. And in the table that I put in the pdf report it shows that also

4. report_pkg (Phase 4): tuition and reports
- `tuition_for_credits` multiplies credits by the rate constant. `tuition_for_student` sums the student's Active credits and calls `tuition_for_credits` (R10).
- `student_transcript` uses a cursor FOR loop to print one line per course, then the GPA, total credits and tuition.
- `course_report` uses an explicit outer cursor (OPEN, FETCH, CLOSE) over the courses, and an inner cursor with a parameter over each course's enrollments. It prints seats left and the grade distribution. Its Computer Science output matches 

README questions that were asked in the assignment

Question 1: Why does reg_constants_pkg have no body, and what must be recompiled if the tuition rate changes next year?
The package only contains constants, which are values. There is no code to run, so no body is needed. If the tuition rate changes, You edit the constant in the specification and recompile, Every package that depends on the specification (reg_util_pkg, registrar_pkg and report_pkg) becomes INVALID and is recompiled so it picks up the new value. In practice only report_pkg uses the rate, but Oracle invalidates all dependents of the specification.

Question 2: When does the initialization section run, and what did I observe?**
It runs once per session, the first time any element of the package is used. On my first call I saw "registrar_pkg loaded for Fall 2024". When I ran it again in the same session, the message did not appear: the package was already in memory, so the section did not run again, and the counters kept their values (the summary showed Enrolled 2, Rejected 4). In a new session (after reconnecting) the message appears again and the counters start from 0.

Question 3: After the ROLLBACK, why did print_session_summary show the counters it did?
The counters did not go back. ROLLBACK only undoes database changes (rows in tables). The counters are package variables stored in session memory, not in a table, so ROLLBACK cannot touch them. After a rolled-back enrollment the summary still shows Enrolled 1, even though the row no longer exists. Only `reset_session` or a new session sets them to zero.

Question 4: Why does changing a package body not force callers to be recompiled, while changing the specification can?
Callers depend only on the specification, which is the public contract: routine names, parameters and types. The body is hidden implementation. If I change only the body, the contract stays the same, so callers stay VALID. If I change the specification (for example, a parameter or a constant), the contract changes, so Oracle marks the dependent objects INVALID and they must be recompiled.


The read me on the question 3 screenshot
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1010, 103, v_msg);
  ROLLBACK;
  registrar_pkg.print_session_summary;   -- still shows Enrolled 1
  registrar_pkg.reset_session;
END;
/








THE ONE TO SHOW

