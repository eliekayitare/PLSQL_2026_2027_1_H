# Assignment 6 – Guarding the Registrar Data (Triggers)

**Course:** INSY 8311 – Database Development with PL/SQL  
**Student:** KAYITESI IRAKOZE Chrissie Clauvine | **ID:** 20251SEN068  
**Branch:** `20251SEN068_clauvine_chrissie_irakoze_kayitesi_assignment6`  
**Schema:** `LECTURE` in `XEPDB1`

**Purpose.** This assignment protects the registrar data (students, courses and enrollments) by enforcing the registrar's business rules R1–R11 with database triggers, and keeps an audit trail of every change to enrollments. Because the rules live in the triggers and not in `registrar_pkg`, they are enforced even when someone bypasses the package and writes to the tables with plain SQL.

## How to run

1. Connect to the database as `lecture` (the lab account) on `localhost:1521`, service name `XEPDB1`.
2. Open each script in SQL Developer and run it with **F5 (Run Script)**, one file at a time, in the order **01 → 07**.
3. Run `01_setup_and_baseline.sql` **only once**: it drops and re-creates the `ENROLLMENT_AUDIT` table and its sequence, so running it later would erase the audit history. Scripts 02–05 can be re-run safely (`CREATE OR REPLACE`).
Assignment 5 must already be installed (reg_constants_pkg and reg_util_pkg), because the triggers and report_pkg use them.
4. Check the output of scripts 02–05 for compile errors before moving to the next one.
5. Run `06_go_live_test.sql` as one block. It works in a single transaction and ends with a `ROLLBACK`, so it leaves the data exactly as it found it and can be repeated.
6. Run `07_trigger_management.sql` afterwards as a **separate** run, because it contains `ALTER TRIGGER` (DDL), which commits (see question 2).

## 1. What is in this folder

| File | Phase | Content |
| --- | --- | --- |
| `01_setup_and_baseline.sql` | 0 | `ENROLLMENT_AUDIT` table and sequence, three baseline queries |
| `02_trg_support_pkg.sql` | 1 | `trg_support_pkg` (error codes, `raise_error`, maintenance mode) + test block |
| `03_validation_triggers.sql` | 2 | `trg_students_validate`, `trg_enrollments_before_insert`, `trg_enrollments_score`, `trg_courses_protect` |
| `04_audit_cascade_triggers.sql` | 3 | `trg_enrollments_audit`, `trg_students_status_cascade`, `trg_enrollments_capacity`, `trg_enrollments_maintenance` |
| `05_report_pkg_audit.sql` | 4 | `report_pkg` re-created with `audit_report` |
| `06_go_live_test.sql` | 5.1 | tests G1–G18 in plain SQL, one transaction, ends with ROLLBACK |
| `07_trigger_management.sql` | 5.2 | DBA script (list, disable/enable, validity, baseline again) |
| `<branch name>.pdf` | – | report: code, screenshots, Go-Live table |

## 2. Phase 0 – baseline (before any trigger)

| Query | Rows returned |
| --- | --- |
| Q1 grade mismatches | **13** (enrollments 2, 14, 16, 24, 31, 35, 43, 47, 53, 62, 68, 69, 73) |
| Q2 courses over capacity | **0** – an empty result is a valid answer: no course exceeds its `max_students` |
| Q3 formatting problems | **0** – all e-mails are lower case and all names are in proper case |
 

## 3. The triggers and the rules they enforce

| Trigger | Table | Timing / level | Events | Rules |
| --- | --- | --- | --- | --- |
| `trg_students_validate` | STUDENTS | BEFORE / row | INSERT OR UPDATE | R1 |
| `trg_enrollments_before_insert` | ENROLLMENTS | BEFORE / row | INSERT | R2, R3, R11 |
| `trg_enrollments_score` | ENROLLMENTS | BEFORE / row | INSERT OR UPDATE OF score, grade | R5, R6 |
| `trg_courses_protect` | COURSES | BEFORE / row | DELETE OR UPDATE OF max_students | R9 |
| `trg_enrollments_audit` | ENROLLMENTS | AFTER / row | INSERT OR UPDATE OR DELETE | R7 |
| `trg_students_status_cascade` | STUDENTS | AFTER / row + WHEN | UPDATE OF status | R8 |
| `trg_enrollments_capacity` | ENROLLMENTS | AFTER / statement | INSERT OR UPDATE OF status | R4 |
| `trg_enrollments_maintenance` | ENROLLMENTS | BEFORE / statement | INSERT OR UPDATE OR DELETE | R10 |

## 4. How the triggers work together

The BEFORE triggers **clean and validate** the new row (names, e-mail, defaults, score, grade, GPA, student status). The AFTER triggers **record and react** (audit row, cascade to other rows, capacity check once the whole statement is done). Every error goes through `trg_support_pkg.raise_error`, so all messages look like `ORA-20103: Course is full: ENG101 has 4 of 3 seats taken`, and no trigger contains an error number or a COMMIT/ROLLBACK.

### Order in which the triggers fire for an INSERT on ENROLLMENTS

1. **BEFORE STATEMENT** – `trg_enrollments_maintenance` (once; stops everything if maintenance mode is on, R10)
2. **BEFORE ROW** – `trg_enrollments_before_insert` (defaults R2, student Active R3, GPA for 500-level R11)
3. **BEFORE ROW** – `trg_enrollments_score` (score range, rounding, derived grade R5/R6). It is declared `FOLLOWS trg_enrollments_before_insert`, so the order is guaranteed and the first error reported is always the same one.
4. The row is inserted; PK, UNIQUE, NOT NULL and the foreign keys are checked.
5. **AFTER ROW** – `trg_enrollments_audit` (audit row `'I'`, R7)
6. **AFTER STATEMENT** – `trg_enrollments_capacity` (R4; if a course is over capacity the error undoes the entire INSERT, including the audit rows of step 5)

(Steps 2–5 repeat for every row of a multi-row insert; steps 1 and 6 run once.)

For `UPDATE students SET status = ...` the chain is: `trg_students_validate` → update → `trg_students_status_cascade` (WHEN OLD = 'Active' AND NEW <> 'Active') → its `UPDATE enrollments` fires steps 1, 5 and 6 above (not the score trigger, because only `status` changes).

## 5. Design decisions

* **Constants and helpers live in `trg_support_pkg`.** Besides the required items I added `c_restricted_level` (5), `c_min_gpa_restricted` (3.0), `has_changed` (NULL-safe comparison, needed because `DECODE` cannot be used in PL/SQL statements and `<>` is never TRUE with a NULL) and `course_level`, so no trigger hardcodes 5, 3.0 or an error number.
* **R6 is value-based:** `UPDATING('GRADE')` and the grade value differs and the score value does not. `SET score = score` (test G1) is therefore allowed and repairs the grade; `SET grade = 'A'` alone is rejected.
* **The grade is always overwritten** with `reg_util_pkg.letter_grade(:NEW.score)`, also on INSERT: a grade supplied without a score is replaced by NULL (R5).
* **R3/R11 lookups use SELECT INTO on STUDENTS and COURSES** – other tables, so no mutating-table error. If the student or course does not exist, the trigger returns and the foreign key reports ORA-02291 (no duplicated check).
* **R4 is statement-level** (see question 1). The query scans all courses once per statement; with a larger database I would use a compound trigger that remembers the touched course ids.
* **Cascade under maintenance mode:** the cascade UPDATE is DML on ENROLLMENTS, so while maintenance mode is on, changing a student's status away from Active also fails with -20108. I kept it: maintenance mode means "ENROLLMENTS is frozen" without exceptions.
* **A NULL e-mail is allowed** because the column is nullable in the lab schema; only a non-NULL e-mail is validated.
* **`ENROLLMENT_AUDIT` has no foreign keys**, so history survives deletes.
* **Test G5 uses explicit NULLs** for date and status. Leaving the columns out would use the column DEFAULTs and would not prove the trigger.

## 6. README questions

### Question 1 – capacity check inside the row-level trigger (R4)

Experiment (run it after script 04, then drop it; do it **before** 06):

```sql
CREATE OR REPLACE TRIGGER trg_q1_experiment
BEFORE INSERT ON enrollments FOR EACH ROW
DECLARE
  v_taken NUMBER; v_max NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_taken FROM enrollments
  WHERE  course_id = :NEW.course_id AND status = 'Active';
  SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;
  IF v_taken >= v_max THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'experiment');
  END IF;
END;
/
INSERT INTO enrollments (enrollment_id, student_id, course_id)
SELECT enrollment_seq.NEXTVAL, student_id, 115
FROM   students WHERE student_id BETWEEN 1020 AND 1022;
ROLLBACK;
DROP TRIGGER trg_q1_experiment;
```

Error obtained (screenshot in the PDF): `ORA-04091: table LECTURE.ENROLLMENTS is mutating, trigger/function may not see it` (followed by `ORA-06512` lines pointing at the trigger).

**Meaning.** While a multi-row INSERT … SELECT is running, the table is half-changed: some rows are already in, others not. A row-level trigger that queries that same table could see an inconsistent state that depends on row order, so Oracle forbids it and raises ORA-04091 instead of returning a possibly wrong count.

**Why the statement-level trigger solves it.** `trg_enrollments_capacity` runs AFTER the statement has finished. The table is no longer mutating, so one `GROUP BY … HAVING` query sees the final, consistent state of all courses, and it checks all inserted rows at once (also when a statement inserts several students into the same course). Raising the error undoes the whole statement.

### Question 2 – ALTER TRIGGER is DDL

Oracle commits implicitly before and after every DDL statement. Any uncommitted change in the session is therefore made permanent the moment `ALTER TRIGGER` runs, and a later ROLLBACK can no longer undo it. If trigger management were inside the Go-Live script, the test data (the new student, the new enrollment, the changed seats, the audit rows) would be committed in the middle of the run, the final ROLLBACK would do nothing, and G18 could not pass. That is why `06_go_live_test.sql` contains no DDL and `07_trigger_management.sql` is a separate script that is run afterwards, and that itself rolls back its test UPDATE **before** the `ALTER TRIGGER … ENABLE`.

### Question 3 – which registrar_pkg checks are redundant now?

The checks for **R3** (student must be Active), **R4** (course capacity) and **R11** (GPA ≥ 3.0 for 500-level courses) are now enforced for every writer, so the same checks in `registrar_pkg` are duplicated business logic.  
**My decision:** remove the duplicated *rule logic* and keep only a thin exception handler that catches -20102, -20103 and -20109 and shows a friendly message. Reasons: (1) one source of truth – two copies of a rule will drift when the rule changes (e.g. the GPA limit); (2) the package check is a "check then insert" and is not safe against another session, whereas the trigger is the last line of defence anyway. I would **keep** a pre-check only where it gives a real benefit, such as a cheap early message in an interactive screen before a long transaction. (Known limitation of my solution too: two sessions inserting the last seat at the same moment can both pass the capacity count; a `SELECT … FOR UPDATE` on the COURSES row would serialise them.)

## 7. Go-Live test – expected results and outcome

**Result: all 18 tests (G1–G18) passed.** The test ran in one transaction, the final `ROLLBACK` restored the original data (75 enrollments, 50 students, no audit rows, and a checksum of all enrollment rows that did not change), and the plain-SQL check after the rollback confirmed it. The full "Actual result" column is in the PDF report.

Test names use the course codes, with the ids from the lab data: course 101 is CS101, 103 is CS202, 110 is CS501 and **course 115 is ENG101**.

| Test | Expected result |
| --- | --- |
| G1 | 71 rows updated; grade mismatch query returns 0 rows |
| G2 | stored as Jane / Doe / jane.doe@email.com / Active |
| G3, G4 | -20101 |
| G5 | inserted with today's date and status Active |
| G6 | -20109 |
| G7 | 1 enrollment set to Dropped |
| G8 | -20102 |
| G9 | allowed (3 Active enrollments) |
| G10 | -20103, insert undone |
| G11 | -20107 |
| G12 | stored as 87.5, grade B |
| G13 / G14 / G15 / G16 | -20104 / -20105 / -20106 / -20108 |
| G17 | I = 1, U = 73 (71 from G1 + 1 cascade in G7 + 1 from G12), D = 0 |
| G18 | 75 enrollments, 50 students, ENG101 (course 115) back to 35 seats, no audit rows |

**Why G17 gives U = 73:** 71 updates come from G1 (`SET score = score` on the 71 enrollments that have a score), 1 from the cascade in G7 (the suspended student's enrollment becomes Dropped) and 1 from G12 (the score change).

**Why enrollment 59 appears twice in the audit report:** it belongs to student 1049, so it gets one "U" line from G1 and a second, identical-looking "U" line from the G7 cascade, because the report prints only score and grade and not the status change from Active to Dropped.

## 8. Lessons learned

* A trigger is only as trustworthy as its ordering: `FOLLOWS` removed an ambiguity I would otherwise only have noticed with two rules failing at once.
* Row-level triggers see one row; rules that need to see a set of rows belong in a statement-level trigger.
* Statement-level atomicity is a strong tool: raising an error in an AFTER STATEMENT trigger cleanly undoes the audit rows and the insert.
* NULL handling needs care in triggers (`<>` with NULL, `UPDATING('X')` being true for `SET x = x`).

## 9. Challenges

* **ORA-04091 (mutating table).** The capacity rule (R4) first looked like a row-level check, but a row-level trigger that counts the rows of its own table fails with `ORA-04091: table LECTURE.ENROLLMENTS is mutating` on a multi-row insert. *Fix:* I moved the rule to the statement-level trigger `trg_enrollments_capacity`, which runs after the statement and may query the table. The same thinking kept the cascade trigger from reading the table it changes.
* **Repairing the grades in G1 without breaking R6.** G1 runs `UPDATE enrollments SET score = score`. Rule R6 forbids changing a grade on its own, and `UPDATING('GRADE')` and `UPDATING('SCORE')` are also true when a column is only named in the SET clause, so a naive check rejects or misses the wrong statements. *Fix:* the rule compares values with a NULL-safe `has_changed` function: it rejects a grade only when the grade value changes while the score value does not. `DECODE` could not be used for this because it is not allowed in PL/SQL statements.
* **ORA-00955 when I re-ran Phase 0.** Running the `CREATE TABLE enrollment_audit` and `CREATE SEQUENCE` statements a second time gave `ORA-00955: name is already used by an existing object`. *Cause:* the objects already existed from the first run. *Fix:* the script drops them first (ignoring "does not exist"), and it must only be run before the triggers exist, because it erases the audit history.
* **ORA-00933 in the last query of the Go-Live script.** The query after the final `PROMPT` failed with `ORA-00933: SQL command not properly ended`. *Cause:* the `PROMPT` line ended with a hyphen, which SQL*Plus and SQL Developer read as "continue on the next line", so the heading was glued to the `SELECT`. *Fix:* I removed the trailing hyphens from all `PROMPT` lines.
* **The Q1 experiment must be dropped before running 06.** The temporary row-level trigger `trg_q1_experiment` also fires on every insert into ENROLLMENTS. *Cause:* if it is left in place, it would interfere with the Go-Live inserts (G5, G6, G8, G10). *Fix:* I ran `ROLLBACK` and `DROP TRIGGER trg_q1_experiment` straight after taking the screenshot.
* **Keeping the Go-Live test inside one transaction.** Any DDL would commit the test data and make the final `ROLLBACK` useless, so trigger management was moved to its own script (`07`).
