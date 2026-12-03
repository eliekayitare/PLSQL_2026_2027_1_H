# Assignment 6 - Guarding the Registrar Data

Cyuzuzo Nyayiha Arsene | 20251SEN176

## How to run

Use Oracle SQL Developer and connect as LECTURER in the lab pluggable database. The original lab tables and the Assignment 5 packages must already exist. An authorized administrator must grant CREATE TRIGGER if it is missing. Enable DBMS output and run each file with F5 in the same session, in this order:

1. `01_setup_and_baseline.sql` - creates the audit table and sequence and runs the baseline checks.
2. `02_trg_support_pkg.sql` - creates the shared error and maintenance package and tests it.
3. `03_validation_triggers.sql` - creates the four validation triggers.
4. `04_audit_cascade_triggers.sql` - demonstrates the mutating-table problem, restores the correct trigger and creates the audit, cascade, capacity and maintenance triggers.
5. `05_report_pkg_audit.sql` - updates the report package with the audit report.
6. `06_go_live_test.sql` - runs G1 to G18, prints the audit report and rolls back the test changes.
7. `07_trigger_management.sql` - checks trigger status, temporarily disables audit, rolls back the test update, enables audit and repeats the baseline checks.

Do not run trigger-management DDL during the Go-Live transaction. The expected custom errors in the tests are not failures when the script prints PASS.

## How the triggers work together

For an enrollment insert, the BEFORE statement maintenance trigger checks whether changes are allowed. The BEFORE row triggers set defaults, check student status and GPA, and calculate the grade. The order between these two row triggers is not explicitly specified, and they do not depend on each other. The AFTER row audit trigger records the change. The AFTER statement capacity trigger checks the final active enrollment counts. If capacity is exceeded, the statement and its audit changes are undone.

The student validation trigger formats names and email and checks status. The student cascade trigger drops active enrollments when a student stops being active. The course protection trigger prevents unsafe deletion and capacity reduction.

## Design decisions and questions

**1. Why does a row-level capacity check cause a mutating-table error?** A row trigger cannot query its own changing table in this situation. Oracle can raise ORA-04091 during the INSERT SELECT experiment. The AFTER statement trigger checks the table after the rows have been processed, avoiding that problem. The experiment screenshot was not supplied, so its actual output still needs confirmation.

**2. Why is ALTER TRIGGER outside the Go-Live test?** ALTER TRIGGER is DDL. Oracle implicitly commits pending work before DDL and commits successful DDL afterward. Using it during the Go-Live test could commit test changes that should be rolled back.

**3. Which Assignment 5 checks are redundant?** The active-student, capacity and minimum GPA checks are now also enforced by triggers. Keeping the package checks can give users earlier, clearer feedback, while the triggers remain the final protection for direct SQL. Duplicate enrollment checks are not replaced by these three trigger rules.

## Actual test results

All 18 Go-Live tests printed PASS. G1 updated 71 rows and found zero grade mismatches. G12 saved 87.5 with grade B. G17 recorded one insert, 73 updates and zero deletes. G18 restored 75 enrollments, 50 students, course 115 capacity of 35 and zero audit rows.

## Baseline and management evidence to confirm

The initial grade mismatch, capacity and formatting query row counts were not supplied. Record the actual three counts from File 1 here, and compare them with File 7. The grade fixes in G1 were rolled back, so the final baseline can still contain the original mismatches. File 7 output and the mutating-table experiment output also need confirmation.

## Challenges and lessons

The first trigger creation attempt returned ORA-01031 (insufficient privileges). Trigger creation requires the appropriate database privilege. The Go-Live output later showed the expected trigger errors and all tests passed. The tests demonstrate the difference between an expected rejection and an unexpected failure, and show why rollback and statement-level checks are useful.

## Submission

Use the Assignment6 folder on the dedicated branch `20251SEN176_Cyuzuzo_Nyayiha_Arsene_assignment6` in the class repository. Commit by phase and push that branch, not main.
