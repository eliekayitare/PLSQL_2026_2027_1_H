# Assignment 6: The AUCA Registrar Module \- Triggers and Audit

Author: Irakoze Prince  
Student ID: 20252SEN131  
Course Code & Name: INSY 8311 \- Database Development with PL/SQL

---

## Project Overview

This assignment adds database-level validation and auditing to the AUCA registrar module. It uses the existing students, courses, and enrollments tables and the shared reg\_constants\_pkg and reg\_util\_pkg packages. The scripts add an enrollment audit table and sequence, a trigger-support package, validation and audit triggers, and an audit report by replacing report\_pkg with its existing operations plus audit\_report.

The triggers enforce rules for every database caller, while the packages centralize error handling, maintenance mode, shared values, and reporting.

## Phase 0: Setup and SQL Baseline

### Script: 01\_setup\_and\_baseline.sql

This script creates ENROLLMENT\_AUDIT and ENROLLMENT\_AUDIT\_SEQ when they are absent. The audit table stores the enrollment, student, and course IDs; the action (I, U, or D); old and new status, score, and grade; and who made the change and when.

The baseline queries report:

1. Grade mismatches between each non-NULL score and its stored grade.  
2. Capacity violations where active enrollments exceed max\_students.  
3. Student formatting issues where email addresses are not lowercase or names are not in proper case.

These queries provide a view of existing data before the triggers are installed.

## Phase 1: Trigger Support Package

### Script: 02\_trg\_support\_pkg.sql

trg\_support\_pkg centralizes trigger error codes and maintenance-mode handling.

### Public elements

* Error-code constants c\_err\_invalid\_student through c\_err\_gpa\_too\_low use the application error range \-20101 to \-20109.  
* raise\_error(p\_code, p\_detail) raises a consistently formatted application error.  
* set\_maintenance\_mode(p\_on) changes the maintenance flag for the current session.  
* is\_maintenance\_mode lets triggers check that flag.

### Private implementation

The package body keeps g\_maintenance\_mode private and uses the private get\_error\_text function to map each public error code to its message. This keeps callers using the supported error and maintenance operations rather than depending on internal state.

The verification block demonstrates two application errors and calls the existing reg\_util\_pkg.round\_score and reg\_util\_pkg.letter\_grade functions.

## Phase 2: Validation Triggers

### Script: 03\_validation\_triggers.sql

The row-level BEFORE triggers normalize and validate values before rows are saved:

* trg\_students\_validate trims and proper-cases student names, lowercases and validates email addresses, defaults a missing status to Active, and accepts only Active, Inactive, Suspended, or Graduated.  
* trg\_enrollments\_before\_insert defaults the enrollment date and status, requires the student to be active, and enforces the minimum GPA for 500-level courses.  
* trg\_enrollments\_score prevents changing a grade without changing its score, clears the grade when the score is NULL, checks the score range, rounds valid scores to the nearest 0.5, and derives the grade with reg\_util\_pkg.  
* trg\_courses\_protect prevents deleting a course with enrollments and prevents reducing course capacity below its active enrollment count.

Validation errors are raised through trg\_support\_pkg.raise\_error, so callers receive the same error codes and message format.

## Phase 3: Audit, Cascade, and Statement Triggers

### Script: 04\_audit\_cascade\_triggers.sql

* trg\_enrollments\_audit runs after each enrollment insert, update, or delete. It writes an audit row with the action and the old/new values.  
* trg\_students\_status\_cascade changes a student's status from Active to a non-active status and marks that student's active enrollments as Dropped. The enrollment changes are also recorded by the audit trigger.  
* trg\_enrollments\_capacity runs after an enrollment insert or status update and checks that active enrollment counts do not exceed course capacity.  
* trg\_enrollments\_maintenance runs before enrollment DML and rejects inserts, updates, or deletes while maintenance mode is on.

The capacity check is statement-level so it can query the completed ENROLLMENTS changes rather than querying that table from a row-level trigger.

## Phase 4: Audit Reporting

### Script: 05\_report\_pkg\_audit.sql

This script replaces the report\_pkg specification and body with the existing tuition and reporting operations plus the new public procedure audit\_report(p\_since DEFAULT TRUNC(SYSTIMESTAMP)).

audit\_report finds enrollments with audit changes since the requested timestamp, prints each enrollment and its changes, and summarizes insert, update, and delete counts. The existing report operations continue to use reg\_util\_pkg and reg\_constants\_pkg.

## Module Organization

1. Baseline layer \- 01\_setup\_and\_baseline.sql creates the audit objects and checks existing data.  
2. Support layer \- 02\_trg\_support\_pkg.sql standardizes errors and session-level maintenance mode.  
3. Validation layer \- 03\_validation\_triggers.sql enforces row rules before data is saved.  
4. Audit and cascade layer \- 04\_audit\_cascade\_triggers.sql records enrollment changes, cascades student status changes, and enforces capacity and maintenance rules.  
5. Reporting layer \- 05\_report\_pkg\_audit.sql adds audit history reporting to report\_pkg.

## Package Dependencies and Execution Order

The existing AUCA schema tables and the Assignment 5 packages reg\_constants\_pkg and reg\_util\_pkg are prerequisites. In particular, the verification block in 02\_trg\_support\_pkg.sql calls reg\_util\_pkg. 05\_report\_pkg\_audit.sql creates or replaces report\_pkg with its existing operations and the added audit\_report.

Run the Assignment 6 scripts in this order:

1. 01\_setup\_and\_baseline.sql  
2. 02\_trg\_support\_pkg.sql  
3. 03\_validation\_triggers.sql  
4. 04\_audit\_cascade\_triggers.sql  
5. 05\_report\_pkg\_audit.sql

The dependency relationships are:

* reg\_util\_pkg uses reg\_constants\_pkg for shared values.  
* trg\_support\_pkg is self-contained; the separate verification block uses reg\_util\_pkg.  
* The validation triggers use trg\_support\_pkg, reg\_constants\_pkg, reg\_util\_pkg, and the registrar tables.  
* The audit and cascade triggers use trg\_support\_pkg, reg\_constants\_pkg, the registrar tables, ENROLLMENT\_AUDIT, and ENROLLMENT\_AUDIT\_SEQ.  
* The extended report\_pkg uses reg\_constants\_pkg, reg\_util\_pkg, the registrar tables, and ENROLLMENT\_AUDIT. It does not depend on trg\_support\_pkg.

## Design Decisions

* Use database triggers for data invariants. Validation runs regardless of which application or script changes the tables.  
* Keep error construction in one package. Trigger code passes a standardized error code and detail to trg\_support\_pkg.raise\_error.  
* Separate row-level and statement-level work. Row triggers inspect and normalize :OLD and :NEW; the capacity check runs after the statement so it can query the resulting enrollment counts.  
* Record old and new values. The audit trigger stores before/after values for changes, making score, status, and grade history reviewable.  
* Keep maintenance state private. Triggers can check the public maintenance functions without exposing the package's internal flag.

## Lessons Learned

* I learned that BEFORE row triggers are useful for normalizing and rejecting individual values before they are stored.  
* I learned to choose trigger timing based on the work: row-level triggers need :OLD and :NEW, while statement-level checks can inspect the final state of a multi-row operation.  
* I learned how to preserve audit history by recording old and new values and using a sequence for audit identifiers.  
* I learned that package variables such as the maintenance flag are session-specific; enabling or disabling maintenance must happen in the same database session that performs the enrollment DML.  
* I also learned of INITCAP, it's existence and use cases.

## Challenges

* Coordinating trigger behavior: A student status change updates enrollments, which in turn invokes enrollment audit and capacity triggers. The trigger timing and event conditions must avoid unintended secondary effects.  
* Keeping validation consistent: The triggers reuse shared constants and utility functions so score, status, grade, and GPA rules do not diverge from the rest of the registrar module.  
* Testing maintenance mode: Because the flag is package state for one session, the test must set the flag and attempt the enrollment DML in that same session, then turn the flag off.

