- Package Dependencies

The four packages are organised in layers so that shared values and reusable functions are defined before the packages that depend on them.

- reg_constants_pkg is the foundation. It contains the fixed business values used by the Registrar Module, such as grade boundaries, score limits, GPA rules, the 500-level GPA requirement, the tuition rate, the Active status value, and the log action names. It does not depend on any of the other three packages.

- reg_util_pkg depends on reg_constants_pkg. Its functions use the constants package for rules such as grade boundaries, score rounding, and the Active enrollment status. It provides reusable read-only functions that are needed by the registrar and reporting packages.

- registrar_pkg depends on both reg_constants_pkg and reg_util_pkg. It uses the constants for business rules and uses utility functions such as seats_left, letter_grade, and student_name instead of repeating their logic.

- report_pkg depends on reg_constants_pkg and reg_util_pkg. It uses the tuition-rate constant and utility functions such as format_rwf, seats_left, and letter_grade when producing reports. It does not depend on registrar_pkg.

The dependency direction is therefore:

- reg_constants_pkg → reg_util_pkg → registrar_pkg

and

- reg_constants_pkg → report_pkg
- reg_util_pkg → report_pkg
- Public and Private Elements
- reg_constants_pkg

- The constants are public because the other packages need to use the same business values. The package contains the grade boundaries, score limits, rounding step, GPA divisor and maximum, 500-level GPA requirement, tuition rate, Active status, and log action names.

- There is no package body because the package only exposes constants and does not contain executable package-body logic. Keeping these values in the specification allows the other packages to reference them directly.

reg_util_pkg
The following functions are public:
- letter_grade
- round_score
- student_name(p_student_id)
- student_name(p_first_name, p_last_name)
- seats_left(p_course_id)
- seats_left(p_course_code)
- format_rwf
They are public because they are shared functions that must be available to other programs and must also be usable inside SQL statements.

- The overloaded versions of student_name and seats_left are public because callers may provide the different parameter forms required by the assignment. The course-code version of seats_left calls the course-ID version so that the seat calculation is implemented only once.
registrar_pkg
The following routines are public:
- enroll_student(p_student_id, p_course_id, p_message)
- enroll_student(p_student_id, p_course_code, p_message)
- record_score(p_enrollment_id, p_score, p_message)
- recalculate_gpa(p_student_id, p_old_gpa, p_new_gpa)
- print_session_summary
- reset_session

- These routines are public because they form the interface that other programs and the integration test use to interact with the Registrar Module.

The following elements are private:
- can_enroll
- log_action
- the session counters
- the session start time
- the current semester variable

- can_enroll is private because it is an internal validation routine used by the enrollment procedures. It should not be called directly by programs outside the package.

- log_action is private because logging is an internal implementation detail. Public routines should perform the required logging without exposing the logging mechanism to callers.

- The session counters, start time, and semester are private because they represent internal package state. Other programs only need the public procedures that display or reset that state; they should not modify the state directly.
report_pkg
The following routines are public:
- tuition_for_student
- tuition_for_credits
- student_transcript
- course_report

- They are public because they are the reporting interface that other programs can call to calculate tuition and produce student and course reports.


- Lessons Learned

- The main lesson from this assignment was how packages can organise PL/SQL code into a clear public interface and a private implementation. The package specification should contain only what other programs need, while internal validation, logging, state variables, and implementation details can remain in the body.

- I learned that a constants package is useful for keeping business rules in one location. This prevents the same values from being hardcoded in several packages and makes future changes easier.

- I also learned how package dependencies work. reg_util_pkg can reuse values from reg_constants_pkg, while registrar_pkg and report_pkg can reuse the constants and shared utility functions. This reduces duplicated code and makes the module easier to maintain.

- The assignment also strengthened my understanding of overloaded functions. Oracle chooses the correct overloaded routine from the number and datatypes of the parameters. Two overloads with identical parameter signatures would not be distinguishable.

- Another important lesson was the difference between package state and database transaction state. The Registrar package keeps session counters in package variables. A ROLLBACK reverses database changes, but it does not automatically restore package variables to their previous values.

- I also learned how package initialization works. The initialization section runs when the package is first instantiated in a session, allowing the package to initialise its private session state before its routines are used.

- Finally, I learned that transaction control should remain with the caller. The packages do not contain COMMIT or ROLLBACK, so the calling script can decide whether changes should be committed or rolled back.


- Challenges Faced

- One challenge was keeping the package interfaces exactly aligned with the required routine names, parameter names, parameter modes, and overloads. A small difference in a specification can prevent the integration test from calling the package correctly.

- Another challenge was separating public and private functionality. It was necessary to decide which routines needed to be visible to other programs and which routines should remain inside the package body. In particular, can_enroll and log_action had to remain private.

- Handling the overloaded functions was another challenge because the parameter signatures had to be different enough for Oracle to determine which version was being called. The course-ID and course-code versions of seats_left were therefore implemented with different parameter datatypes.

- Maintaining the session counters while also testing transaction rollback required careful separation between package state and database data. The integration test changes database rows and later rolls them back, while the package variables are controlled separately through the public reset procedure.

- The cursor requirements in report_pkg also required attention. The course report needed an explicit outer cursor and a parameterized inner cursor, and the cursors needed to be closed correctly, including when an exception occurs.

- Another challenge was avoiding repeated business logic and hardcoded rule values. The packages were designed to use reg_constants_pkg for fixed business values and reg_util_pkg for reusable calculations instead of implementing the same rules in multiple places.

Phase 1 README Question

- Why does reg_constants_pkg have no body, and what would have to be recompiled if the tuition rate changed next year?

reg_constants_pkg has no body because it contains only public constants and no executable package-body routines. The constants are declared in the package specification so that the other packages can reference them directly.

- If the tuition rate changes, the value of c_tuition_per_credit in reg_constants_pkg must be changed and the package specification must be recompiled. 

Because the constant is part of the package specification, dependent objects that use that specification may also need to be recompiled or invalidated and revalidated by Oracle.

Phase 3 README Question

- When does the initialization section run, and what happens when the package is called again in the same session and then in a new session?

The package initialization section runs when the package is first instantiated in a database session. It records the session start time, obtains the current semester, and prints the package-loaded message.

- When the package is used again in the same session, the initialization section does not run again 

Because the package has already been instantiated in that session. The existing package state remains available until the session ends or the state is changed by one of the package's public procedures.

- When the package is used in a new database session, the package is instantiated again. Its initialization section therefore runs again, creating new session state and a new session start time.


Phase 5 README Question 3

- After the ROLLBACK, why do the session counters not go back to their earlier values?

The ROLLBACK reverses database changes made during the integration test, such as the test enrollment and the rows written to REGISTRAR_LOG. It does not roll back PL/SQL package variables.

The session counters are stored as package state in memory, not as database rows. Therefore, after the rollback, the counters remain at the values they had reached during the test. They only return to zero when reset_session is called or when a new database session creates a new instance of the package.

Phase 5 README Question 4

- Why does changing a package body not force the objects that call the package to be recompiled, while changing its specification can?

A package specification defines the public interface that other programs depend on. If the specification changes, the interface or information visible to dependent objects may have changed, so dependent objects can become invalid and may need to be recompiled.

A package body contains the implementation of the routines whose public interface remains unchanged. When only the body changes, callers can normally continue using the same public specification, so they do not normally need to be recompiled.