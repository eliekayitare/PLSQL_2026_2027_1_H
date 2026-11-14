# AUCA Registrar Module – Assignment 4

Course: INSY 8311 – Database Development with PL/SQL  
Student: Thierry MPIRIWENIMANA  
Student ID:20251SEN152  

 1. Project Overview

This project implements a small **AUCA Registrar Module** using Oracle PL/SQL. The purpose is to move registrar operations away from direct manual `INSERT` and `UPDATE` statements and place the main business rules inside stored functions and procedures.

The module works with the existing `STUDENTS`, `COURSES`, and `ENROLLMENTS` tables and adds a `REGISTRAR_LOG` table and sequence for recording important actions.

The project is divided into five phases:

- **Phase 0:** Setup, logging table, sequence, and SQL baseline.
- **Phase 1:** Helper functions.
- **Phase 2:** Core procedures.
- **Phase 3:** Batch GPA processing and course reports using cursors.
- **Phase 4:** Registration Day integration testing.


2. Phase 0  Setup and SQL Baseline

## 2.1 Registrar Log

I created the `REGISTRAR_LOG` table to keep a record of actions performed by the registrar module. The table stores the action, student and course involved, details, the database user, and the time of the action.

I also created `REGISTRAR_LOG_SEQ`, which supplies the log IDs.

The allowed actions are:

- `ENROLL`
- `ENROLL_REJECTED`
- `SCORE`
- `SCORE_REJECTED`
- `GPA_UPDATE`

This provides a central audit trail for the module.

2.2 SQL Baseline

Before using the stored functions and procedures, I used three SQL queries as a snapshot of the existing data:

# GPA check

This query compares the stored GPA of students with the GPA calculated from their graded scores.

# Students waiting for grades

This query identifies students who have at least one enrollment where the score is still `NULL`.

These baseline queries are useful later when checking whether GPA recalculation and other module operations behave as expected.

# 3. Phase 1 – Helper Functions

Five standalone functions were implemented.

# 3.1 `fn_letter_grade`

Purpose:Convert a numeric score into a letter grade.

The function returns:

- `A` for 90 and above
- `B` for 80 to below 90
- `C` for 70 to below 80
- `D` for 60 to below 70
- `F` for below 60

If the score is `NULL`, the function returns `NULL`.

This function implements **R6**.

# 3.2 `fn_student_name`

Purpose:Return the student's first and last name from the student ID.

The function uses `SELECT ... INTO` to retrieve the student's name. If the ID does not exist, it returns an unknown-student message.

# 3.3 `fn_seats_left`

Purpose:Calculate the number of seats remaining in a course.

The calculation is:

```text
maximum students - active enrollments
```

The function only counts enrollments whose status is `Active`.

# 3.4 `fn_student_average`

Purpose:Calculate the average of a student's graded scores.

Only scores that are not `NULL` are included. The result is rounded to two decimal places. If the student has no graded course, the function returns `NULL`.

# 3.5 `fn_can_enroll`

This is the main enrollment validation function.

It checks the enrollment conditions in the required order:

1. `STUDENT NOT FOUND`
2. `STUDENT NOT ACTIVE`
3. `COURSE NOT FOUND`
4. `ALREADY ENROLLED`
5. `COURSE FULL`
6. `GPA TOO LOW` for a 500-level course
7. `OK` if all checks pass

## Why `VARCHAR2` instead of `BOOLEAN`?

I used `VARCHAR2` because the function must return not only a yes/no result but also the reason why an enrollment failed.

For example:

```text
OK
ALREADY ENROLLED
COURSE FULL
GPA TOO LOW
```

# 4. Phase 2 – Core Procedures

# 4.1 `pr_log_action`

This procedure inserts one action into `REGISTRAR_LOG`.

It receives:

- action
- student ID
- course ID
- optional details

It uses `REGISTRAR_LOG_SEQ.NEXTVAL`, `USER`, and `SYSDATE`.

The procedure is reused by the other procedures instead of duplicating logging logic.

# 4.2 `pr_round_score`

This procedure uses an `IN OUT` parameter.

The input score is rounded to the nearest 0.5 and returned through the same parameter.

For example:

```text
87.3 → 87.5
```

This implements R5

## 4.3 `pr_enroll_student`

This procedure controls student enrollment.

The process is:

1. Call `fn_can_enroll`.
2. If the result is `OK`, insert an active enrollment.
3. Log the successful enrollment using `pr_log_action`.
4. Return an enrollment-success message.
5. If validation fails, do not insert an enrollment.
6. Log `ENROLL_REJECTED` with the reason.
7. Return the rejection message.

This procedure therefore centralises the enrollment rules instead of allowing staff to insert enrollment rows directly.

## 4.4 `pr_record_score`

This procedure records a score for an existing enrollment.

The process is:

1. Check that the score is between 0 and 100.
2. Find the enrollment.
3. Round the score using `pr_round_score`.
4. Determine the letter grade using `fn_letter_grade`.
5. Update both `score` and `grade`.
6. Use `SQL%ROWCOUNT` to verify the update.
7. Log the successful score change or rejection.
8. Return a message to the caller.

For example, a score such as `87.3` should become `87.5`, which receives grade `B`.

## 4.5 `pr_recalculate_gpa`

This procedure recalculates a student's GPA.

It:

1. Retrieves the old GPA.
2. Calls `fn_student_average`.
3. Leaves the GPA unchanged if there are no graded courses.
4. Calculates the new GPA according to R7.
5. Updates the student only when the GPA changes.
6. Logs the change using `GPA_UPDATE`.

The procedure returns both the old and new GPA through `OUT` parameters.

# 5. Phase 3 – Batch Processing and Reports

# 5.1 `pr_recalculate_all_gpas`

This procedure processes active students using a cursor `FOR` loop.

It accepts:

```text
p_min_graded IN NUMBER DEFAULT 1
p_changed OUT NUMBER
p_unchanged OUT NUMBER
```

For each active student who has at least the required number of graded courses, it calls `pr_recalculate_gpa`.

The procedure counts:

- students whose GPA changed
- students whose GPA stayed the same

It was tested using both the default parameter and named notation with `p_min_graded => 3`.

# 5.2 `pr_course_report`

This procedure generates a course report.

It uses:

- an explicit outer cursor for courses
- an inner parameterized cursor for enrollments

For each course it reports:

- course code
- course name
- instructor
- seats left
- number of graded students
- average score
- A/B/C/D/F grade distribution

The report can be generated for:

```text
Computer Science
English
All departments
```

The course report reuses `fn_seats_left` instead of repeating its calculation.

---

# 6. Phase 4 – Registration Day Test

Phase 4 combines the module components into one integration test.

The test changes the requested test conditions, processes the enrollment requests, records scores, recalculates GPAs, generates the Computer Science report, checks the log, checks object validity, and finally performs a `ROLLBACK`.

The purpose of using `ROLLBACK` at the end is to make the test repeatable without permanently changing the original database data.

# 6.1 Log Verification

The expected action counts for the Registration Day test are:

```text
ENROLL            1
ENROLL_REJECTED   6
SCORE             2
SCORE_REJECTED    2
GPA_UPDATE        2
```

**Actual result from my database:**

```text
[PASTE YOUR ACTUAL LOG SUMMARY HERE]
```

# 6.2 Rollback Verification

After the test finishes, the transaction is rolled back.

Expected final state:

```text
ENROLLMENTS: 75 rows
REGISTRAR_LOG: no rows created by the test
```

**Actual result from my database:**

```text
[PASTE YOUR ACTUAL ROLLBACK VERIFICATION HERE]
```


# 9. Important Design Decisions

## Reusing functions and procedures

Where one object already performs a required operation, another object calls it instead of duplicating the logic.

Examples:

- `pr_enroll_student` calls `fn_can_enroll`.
- `fn_can_enroll` calls `fn_seats_left` and `fn_student_average`.
- `pr_record_score` calls `pr_round_score` and `fn_letter_grade`.
- GPA procedures call `pr_recalculate_gpa`.
- `pr_course_report` calls `fn_seats_left`.
- Other procedures use `pr_log_action` for logging.

This keeps the business rules in one place.

## `IN`, `OUT`, and `IN OUT` parameters

The project demonstrates the three main parameter modes:

- `IN`: supplies a value to a function or procedure.
- `OUT`: returns a value to the caller.
- `IN OUT`: receives a value, changes it, and returns the changed value.

`pr_round_score` is the main example of `IN OUT`, while the enrollment, score, and GPA procedures use `OUT` parameters for messages and calculated values.

## No transaction control inside module procedures

The procedures do not contain `COMMIT` or `ROLLBACK`. The Registration Day test controls the transaction and rolls it back at the end.

This makes the module safer to reuse because the calling program decides whether the complete operation should be saved or undone.


# 11. Lessons Learned

Through this project I practiced how standalone PL/SQL functions and procedures can be combined to build a small database application rather than writing independent SQL statements for every operation.

I learned the importance of validating data before changing tables, especially when several business rules have to be checked in a particular order.

I also practiced:

- using `IN`, `OUT`, and `IN OUT` parameters;
- returning useful messages from procedures;
- calling PL/SQL functions from SQL;
- using cursors for row-by-row processing;
- using `SQL%ROWCOUNT` and other cursor attributes;
- reusing existing functions and procedures;
- keeping an audit log of important operations;
- using a transaction test with `ROLLBACK`.

The most important lesson for me was that database logic can be organised into reusable components so that the same rule does not have to be rewritten in several places.



#  Challenges Faced

The enrollment function has several possible failure conditions. The checks have to be performed in the specified order so that the first applicable reason is returned.

The score procedure has to distinguish between an invalid score, a missing enrollment, and a valid score. The valid score must also be rounded before the letter grade is calculated.
