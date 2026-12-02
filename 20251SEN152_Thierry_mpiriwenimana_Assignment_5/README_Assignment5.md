Name:Thierry Mpiriwenimana
ID:20251SEN152


# Question 1: SQL queries

## Task 1.1: Student enrollment and tuition

1.  Start with the students table.
2.  Join enrollments and courses so the student information remains
    visible even when a student has no active enrollment.
3.  Limit the results to student IDs 1001 through 1010.
4.  Group the results by student.
5.  Display each student's full name, number of enrollments, total
    credits and tuition.
6.  Check that the tuition is calculated using the assignment's rate of
    150,000 per credit.

## Task 1.2: Grade distribution

1.  Start from the courses table.
2.  Join enrollments and departments.
3.  Filter the results to the Computer Science department.
4.  Count scores in the A, B, C, D and F ranges.
5.  Count enrollments that do not have a score yet.
6.  Group the results by course and review the distribution.

## Task 1.3: Database objects

1.  Query the objects in the current schema.
2.  Display the object name, object type and compilation status.
3.  Filter the results to standalone functions and procedures.
4.  Use this result as a baseline before creating the packages.

------------------------------------------------------------------------

# Question 2: Constants package

## Task 2.1: Create the constants package

1.  Open the script for Question 2.
2.  Create the package specification for `REG_CONSTANTS_PKG`.
3.  Add the grade boundaries for A, B, C and D.
4.  Add the minimum and maximum score and the score-rounding step.
5.  Add the GPA divisor, maximum GPA and minimum GPA.
6.  Add the active student status and registration action names.
7.  Compile the package and check that it is valid.

The constants package keeps values in one place so the other packages
can use the same rules.

------------------------------------------------------------------------

# Question 3: Utility package

## Task 3.1: Create the utility package body

1.  Open the script for Question 3.
2.  Create the package body for `REG_UTIL_PKG`, using the matching
    package specification.
3.  Implement the letter-grade function.
4.  Implement the score-rounding function.
5.  Implement the student-name function that accepts a student ID.
6.  Implement the overloaded student-name function that accepts first
    and last names.
7.  Implement the seats-left function that accepts a course ID.
8.  Implement the overloaded seats-left function that accepts a course
    name or code as used in the assignment.
9.  Implement the RWF formatting function.
10. Compile the package and check for errors.

## Task 3.2: Test the utility functions

1.  Run the provided test query.
2.  Check the letter grade and rounded score.
3.  Compare the student name returned from the ID with the name returned
    from the two name parts.
4.  Compare the seats-left results.
5.  Check that the tuition amount is formatted as RWF.
6.  Confirm that the results are sensible before using these functions
    in the registrar and report packages.

------------------------------------------------------------------------

# Question 4: Registrar package

## Task 4.1: Create the package specification

1.  Open the script for Question 4.
2.  Create the registrar package specification.
3.  Declare the enrollment procedure that accepts a course ID.
4.  Declare the overloaded enrollment procedure that accepts a course
    code.
5.  Declare the score-recording procedure.
6.  Declare the GPA recalculation procedure.
7.  Declare the session-summary and session-reset procedures.
8.  Compile the specification.

## Task 4.2: Add enrollment validation

1.  Create the registrar package body.
2.  Add the internal enrollment-checking function.
3.  Check that the student exists.
4.  Check that the student is Active.
5.  Check that the course exists.
6.  Check that the student is not already enrolled in the course.
7.  Check that the course has available seats.
8.  Return the first validation result so the enrollment procedure can
    decide whether to proceed.

## Task 4.3: Implement enrollment

1.  Complete the enrollment procedure that accepts a course ID.
2.  Call the enrollment-checking function.
3.  If the request is rejected, return a message explaining the reason.
4.  If it is accepted, retrieve the course information.
5.  Insert the enrollment.
6.  Retrieve the student's name and return a success message.
7.  Complete the overloaded procedure that accepts a course code.
8.  Test both ways of enrolling.

## Task 4.4: Record a score

1.  Complete the score-recording procedure.
2.  Reject a score that is null or outside the 0--100 range.
3.  Check that the enrollment exists.
4.  Round the score using the utility package.
5.  Get the letter grade using the utility package.
6.  Update the enrollment with the score and grade.
7.  Return a message showing the saved score and grade.
8.  Test a valid score, an invalid score and a missing enrollment.

## Task 4.5: Recalculate GPA

1.  Complete the GPA recalculation procedure.
2.  Retrieve the student's current GPA.
3.  Calculate the average of the student's graded enrollments.
4.  Convert the average to GPA using the assignment's divisor and
    rounding rule.
5.  Keep the previous GPA if the student has no graded courses.
6.  Return both the old and new GPA.
7.  Test the procedure with a student who has scores and a student
    without graded courses.

## Task 4.6: Session summary and reset

1.  Add session counters for successful and rejected enrollments.
2.  Add counters for saved and rejected scores.
3.  Add a counter for GPA updates.
4.  Record the session start time and current semester.
5.  Complete the session-summary procedure so it displays the counters.
6.  Complete the reset procedure so all counters return to zero.
7.  Run the registrar test block and review the messages and summary.

------------------------------------------------------------------------

# Question 5: Report package

## Task 5.1: Tuition functions

1.  Open the script for Question 5.
2.  Create the report package specification.
3.  Declare the function that calculates tuition from a number of
    credits.
4.  Declare the function that calculates tuition for a student.
5.  Create the package body.
6.  Make sure the tuition-per-credit constant is available in the
    constants package.
7.  Compile and test the functions.
8.  Run the student tuition query for students 1001 through 1010.

## Task 5.2: Student transcript

1.  Add the transcript procedure to the report package specification.
2.  Implement the transcript procedure in the package body.
3.  Retrieve the student's enrolled courses.
4.  Display each course code, course name, credits, score and grade.
5.  Display ungraded courses clearly.
6.  Display the student's GPA, total credits and tuition.
7.  Test the transcript using the student ID provided in the assignment.

## Task 5.3: Course report

1.  Add the course-report procedure to the package specification.
2.  Give the department parameter a default value so the procedure can
    report all departments.
3.  Create a cursor for the courses.
4.  Create a parameterized cursor for enrollments in each course.
5.  Count each grade and the number of ungraded enrollments.
6.  Calculate the available seats using the utility package.
7.  Display each course, its department, seats left and grade
    distribution.
8.  Test the report for Computer Science.
9.  Test it again without a department to display all departments.

------------------------------------------------------------------------

# Question 6: Database objects and dependencies

## Task 6.1: Inspect the packages

1.  Run the query that lists the four main packages.
2.  Review each package's object type and status.
3.  Review the source-line count and last modification time.
4.  Confirm that the package specifications and bodies are present.

## Task 6.2: Check dependencies

1.  Run the dependency query for the constants and utility packages.
2.  Identify which packages depend on `REG_CONSTANTS_PKG`.
3.  Identify which packages depend on `REG_UTIL_PKG`.
4.  Review the results before making any changes.

## Task 6.3: Recompile the registrar package

1.  Recompile the registrar package body.
2.  Check the package status again.
3.  Confirm that it remains valid after recompilation.

## Task 6.4: Retire old standalone routines

1.  List the standalone functions and procedures that remain in the
    schema.
2.  Check whether any package still depends on the old routines.
3.  Review the dependency results before dropping anything.
4.  Use the assignment's safe cleanup process to remove only routines
    that are no longer referenced.
5.  Review the final list of functions, procedures and packages.
6.  Confirm that the main packages remain available and valid.
