# Assignment 6: Step-by-Step Guide

Student: Thierry Mpiriwenimana  
Student ID: 20251SEN152

## Question 1 — Check the existing data

First, take a look at the data already in the Registrar database. These checks show whether anything needs attention before you add the triggers.

### Step 1: Find grade mismatches

Compare each enrollment's saved grade with the grade that should be assigned based on its score.

1. Run the grade-mismatch query.
2. Review the student name, course, score, stored grade, and correct grade.
3. If rows appear, those enrollments have grades that do not match the assignment's grading rules.
4. If no rows appear, the query did not find any mismatches.

### Step 2: Check course capacity

Find courses whose active enrollment count is greater than the maximum number of students allowed.

1. Run the capacity-check query.
2. Compare the active enrollment count with the course capacity.
3. Any returned course has exceeded its capacity.
4. If no rows appear, the query did not find a capacity violation.

### Step 3: Check student name and email formatting

Check whether student emails are lowercase and first and last names use the expected capitalization.

1. Run the formatting-check query.
2. Review any returned student records.
3. A returned row means at least one of the checked fields does not follow the expected format.

Keep these results in mind. The assignment asks you to run the same baseline checks again later.

---

## Question 2 — Create the trigger support package

In this question, you build `TRG_SUPPORT_PKG`. It keeps the application's error codes and messages together, so the triggers can report problems in a consistent way. It also keeps track of whether the Registrar is in maintenance mode.

### Step 1: Create the package specification

Create the package specification first. It should declare:

- The error constants used in the assignment
- The `RAISE_ERROR` procedure
- The procedure that turns maintenance mode on or off
- The function that checks whether maintenance mode is active

The specification tells Oracle which package members other database objects can use.

### Step 2: Create the package body

Create the package body after the specification.

The body should:

1. Store the maintenance-mode state.
2. Convert an error code into a readable message.
3. Add optional details to the message when provided.
4. Raise the application error using the supplied error code.
5. Set and return the maintenance-mode state.

Compile the package and make sure it is valid before testing it.

### Step 3: Test the error handling

Run the test block from Question 2.

1. Test the course-full error.
2. Test the invalid-score error.
3. Check the displayed `SQLCODE` and `SQLERRM` values.
4. Confirm that the error numbers and messages match the cases you tested.
5. Check the utility package calls included in the test and confirm that they return the expected letter grade and rounded score.

The test should display the intended application error messages, not an unexpected compilation or runtime error.

---

## Question 3 — Create the enrollment triggers

Now you will add triggers that respond automatically when enrollment or student information changes. Work on one trigger at a time and compile it before starting the next; this makes mistakes easier to find.

### Step 1: Create the enrollment audit trigger

Create `TRG_ENROLLMENTS_AUDIT`.

This trigger records changes to `ENROLLMENTS` when a row is inserted, updated, or deleted.

1. Make sure the audit table and sequence exist before creating the trigger.
2. Identify whether the operation was an insert, update, or delete.
3. Record the enrollment and related student/course identifiers.
4. Save the old and new status, score, and grade where applicable.
5. Record who made the change and when it happened.
6. Compile the trigger and check that Oracle reports it as valid.

### Step 2: Create the student status cascade trigger

Create `TRG_STUDENTS_STATUS_CASCADE`.

This trigger responds when a student's status changes from `Active` to another status, or becomes null.

1. Create the trigger on the `STUDENTS` table.
2. Make it run after the student's status is updated.
3. Change that student's active enrollments to `Dropped`.
4. Compile the trigger.
5. Check that Oracle reports it as valid.

This keeps enrollment records consistent when a student is no longer active.

### Step 3: Create the enrollment capacity trigger

Create `TRG_ENROLLMENTS_CAPACITY`.

This trigger checks whether active enrollments cause a course to exceed its maximum capacity.

1. Create the trigger for enrollment inserts and status updates.
2. Count active enrollments for the courses.
3. Compare the count with each course's maximum student limit.
4. If a course exceeds its limit, use the support package to raise the course-full error.
5. Compile the trigger and confirm that it is valid.

### Step 4: Create the maintenance-mode trigger

Create `TRG_ENROLLMENTS_MAINTENANCE`.

This trigger blocks enrollment changes while the Registrar is in maintenance mode.

1. Create the trigger on `ENROLLMENTS`.
2. Make it run before insert, update, or delete statements.
3. Check the maintenance-mode setting in `TRG_SUPPORT_PKG`.
4. If maintenance mode is active, raise the specified application error.
5. Compile the trigger and confirm that it is valid.

---

## Question 4 — Inspect and test your database objects

In the last question, check that the triggers and packages are working and that they are in the correct state.

### Step 1: List the triggers

Run the query that displays each trigger's name, table, type, triggering event, and status.

Review the output and make sure the triggers you created appear in the list.

### Step 2: Test the audit trigger while disabled

This part temporarily disables the audit trigger to prove that it controls the audit records.

1. Disable `TRG_ENROLLMENTS_AUDIT`.
2. Run the assignment's test update.
3. Check how many enrollment rows were affected.
4. Check whether any new audit rows were created.
5. The expected audit-row count while the trigger is disabled is zero.
6. Roll back the test change.
7. Enable the audit trigger again.

When the test is finished, turn the audit trigger back on so it can record changes during normal use.

### Step 3: Check trigger and package status

Run the validation queries provided in the assignment.

1. Check each trigger's compile status.
2. Check whether each trigger is enabled.
3. Check the status of the Registrar-related packages.
4. Confirm that the objects are valid and that the triggers are enabled.

If an object is invalid, review its compilation errors and correct them before completing the assignment.

### Step 4: Run the baseline checks again

Run the three checks from Question 1 again:

- Grade mismatches
- Course capacity
- Student name and email formatting

Compare the results with the earlier baseline. This verifies the data state after creating and testing the triggers.

---

## Troubleshooting

### A package or trigger does not compile

- Check whether its referenced package or table was created first.
- Create the package specification before its body.
- Review Oracle's compilation error details.
- Correct the error and compile the object again.

### An application error appears during testing

- Read the error number and message carefully.
- Confirm whether the test is supposed to raise that error.
- Check that the correct error constant is being used.
- If the error was unexpected, review the trigger condition and the data being tested.

### No audit row appears

- Check that `TRG_ENROLLMENTS_AUDIT` is enabled.
- Confirm that the insert, update, or delete actually affected a row.
- If you intentionally disabled the trigger for Question 4, enable it again after the test.

### The capacity trigger raises an error

- Check the course's maximum capacity.
- Check how many enrollments currently have `Active` status.
- Make sure the test data does not already exceed the course limit.

### Maintenance mode blocks an enrollment change

This is expected when maintenance mode is active. Turn maintenance mode off using the package before performing normal enrollment changes.

