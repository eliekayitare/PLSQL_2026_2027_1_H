# Student Registration System (Oracle PL/SQL)

This project is a collection of Oracle SQL and PL/SQL scripts for running a student registration database. It covers enrolling students in courses, recording scores, working out GPAs, and printing course reports. The logic lives in reusable functions and procedures, with an audit log that tracks changes and a final "registration day" test that exercises everything end to end.

> **Author:** Nkurunziza Umberto Andy
> **Student ID:** 29815
> **Course / Assignment:** _Course code and assignment title_
> **Database:** Oracle (developed in SQL Developer, schema `LECTURER`)

---

## Project files

| File | Purpose |
|------|---------|
| `01_setup_and_baseline.sql` | Checks the existing data before any code is written |
| `02_functions.sql` | Functions for lookups, grading, and enrollment rules |
| `03_procedures.sql` | Procedures for enrolling, scoring, GPA recalculation, and logging |
| `04_batch_and_reports.sql` | Batch GPA recalculation and the course report |
| `05_registration_day_test.sql` | A full test run in one transaction, rolled back at the end |

Run the scripts in numerical order, because each one builds on the last.

---

## Database objects

### Tables

- `STUDENTS`: student details, including the stored `GPA`
- `COURSES`: `COURSE_CODE`, `COURSE_NAME`, `CREDITS`, `INSTRUCTOR`, `DEPARTMENT`, `MAX_STUDENTS`, and `SEMESTER`
- `ENROLLMENTS`: connects students to courses, with a `STATUS` (such as `Active`) and a `SCORE`
- `REGISTRAR_LOG`: the audit trail (`LOG_ID`, `ACTION`, `STUDENT_ID`, `COURSE_ID`, `DETAILS`, `LOGGED_BY`, `LOGGED_AT`)
- `REGISTRAR_LOG_SEQ`: the sequence that generates each `LOG_ID`

### Functions (`02_functions.sql`)

| Function | Description |
|----------|-------------|
| `FN_STUDENT_NAME` | Returns a student's full name from their ID |
| `FN_STUDENT_AVERAGE` | Returns the average score across a student's graded enrollments |
| `FN_LETTER_GRADE` | Converts a numeric average into a letter grade |
| `FN_SEATS_LEFT` | Returns how many open seats a course has |
| `FN_CAN_ENROLL` | Checks eligibility and returns `OK`, `COURSE FULL`, or `GPA TOO LOW` |

`FN_CAN_ENROLL` applies these rules in order:

1. If the course has no seats left, it returns `COURSE FULL`.
2. If the course code starts with `5`, the student needs a GPA of at least **3.0**, otherwise it returns `GPA TOO LOW`.
3. If neither rule applies, it returns `OK`.

Every function can be called directly inside a `SELECT` statement.

### Procedures (`03_procedures.sql` and `04_batch_and_reports.sql`)

| Procedure | Description |
|-----------|-------------|
| `PR_LOG_ACTION` | Adds an entry to `REGISTRAR_LOG` |
| `PR_ENROLL_STUDENT` | Enrolls a student once `FN_CAN_ENROLL` approves |
| `PR_RECORD_SCORE` | Records a score for an enrollment |
| `PR_ROUND_SCORE` | Rounds a score value |
| `PR_RECALCULATE_GPA` | Recalculates one student's GPA, logs the change, and returns the old and new GPA |
| `PR_RECALCULATE_ALL_GPAS` | Runs the GPA recalculation for every student in a single batch |
| `PR_COURSE_REPORT` | Prints a report for one department, or all departments, using `DBMS_OUTPUT` |

**GPA formula:** `LEAST(4, ROUND(average_score / 25, 2))`. This scales a 0-100 average to a 4.0 scale and caps it at 4.0.

**Course report contents:** for every course, the report lists the code and name, instructor, seats left, number of graded students, average score, and a grade distribution from A to F. Department totals appear at the end.

---

## Baseline checks (`01_setup_and_baseline.sql`)

This script looks at the data before any code is written:

- **Fill rate:** the percentage of seats taken in each course (active enrollments against `MAX_STUDENTS`)
- **GPA check:** students whose stored GPA differs from the calculated GPA by more than 0.5
- **Waiting for grades:** students who still have ungraded enrollments, found with `EXISTS` and a subquery

It also lists all compiled functions and procedures in the schema from `USER_OBJECTS`.

---

## Registration day test (`05_registration_day_test.sql`)

The last script simulates a full registration day:

1. Enroll students and record scores.
2. Recalculate the GPA for a student (for example `1010`) and print the old and new values.
3. Print the report with `pr_course_report('Computer Science')`.
4. Verify the results by checking log entries grouped by action and the status of all objects in `USER_OBJECTS`.
5. Run `ROLLBACK` to undo every test change, then confirm the row counts are back to normal. The log should show `0` rows afterward.

---

## How to run

1. Open **SQL Developer** and connect as the `LECTURER` user.
2. Enable output with `SET SERVEROUTPUT ON`.
3. Run each script with **Run Script (F5)** in this order: `01` → `02` → `03` → `04` → `05`.
4. Confirm everything compiled by checking that `STATUS = 'VALID'` in `USER_OBJECTS`.

---

## Notes

- The test script finishes with a `ROLLBACK`, so it leaves your data unchanged.
- `REGISTRAR_LOG` and its sequence must exist before you compile the procedures that write to them.
- Some scripts use SQL*Plus-style commands such as `SET LINESIZE` and `COLUMN ... FORMAT`. These work in SQL Developer's script runner (F5) but not in the single-statement runner (Ctrl+Enter).
