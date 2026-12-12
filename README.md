# Registrar Module, Assignment 5 (Packages)

**Author:** Fiacre Mugisha | **ID:** 26854
**Branch:** 26854_fiacre_mugisha_assignment5
**Database:** Oracle XEPDB1, user LECTURER

## Overview

In Assignment 4 I had separate procedures and functions. For this assignment I moved everything into four packages: constants, utilities, registrar operations and reports. Values like the pass mark, the tuition rate and the log action names are now written once and used everywhere. I installed it with numbered scripts, then tested it with an integration script and some data dictionary queries.

## How the module is organised

| File | What it contains |
|------|------------------|
| 01_setup_and_baseline.sql | Creates REGISTRAR_LOG and its sequence only if missing, then a baseline query of active enrollments, total credits and tuition per student |
| 02_reg_constants_pkg.sql | `reg_constants_pkg`, specification only: grade bounds, pass mark, score range and step, GPA divisor and maximum, 500-level rules, tuition per credit, status values, log action names |
| 03_reg_util_pkg.sql | `reg_util_pkg`: helper functions such as `student_name`, `seats_left` (by ID and by course code), rounding, letter grade and `format_rwf` |
| 04_registrar_pkg.sql | `registrar_pkg`: `enroll_student` (two versions), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` |
| 05_report_pkg.sql | `report_pkg`: `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report` |
| 06_integration_test.sql | One test run with a session summary, ending in ROLLBACK |
| 07_package_management.sql | Queries on `USER_OBJECTS`, `USER_SOURCE` and `USER_DEPENDENCIES` to check the packages |

Run the scripts in numerical order.

## Business rules covered

R1 to R10 are applied across the packages. Tuition (R10) is credits multiplied by 150,000 per credit, shown in RWF.

## Design decisions

1. **Why `reg_constants_pkg` has only a specification:** It only holds constants, so there is no code to put in a body. The other packages read from it, so if a rule changes (like the tuition rate) I only change it in one place.
2. **Why `seats_left` and `enroll_student` are overloaded:** Sometimes I have the course ID and sometimes only the course code, and I wanted to call the same name either way. The code version just finds the ID and calls the ID version, so I did not write the logic twice.
3. **Why `can_enroll`, `log_action` and `reject_enrollment` are private:** They are only helper steps inside enrollment. If they were public, someone could call them directly and skip the checks or write wrong log rows. Keeping them private also means I can change them later without breaking other code.
4. **Why `g_start`, `g_semester` and the session counters live in the package:** Package variables keep their values for the whole session, so the counters keep adding up between calls. `print_session_summary` then shows the totals, and `reset_session` sets them back to 0.
5. **Why `can_enroll` returns VARCHAR2 instead of BOOLEAN:** BOOLEAN only says yes or no and cannot be used in SQL. With VARCHAR2 I return NULL when everything is fine, or the reason it failed. That reason goes straight into `p_message` and the log.

## Testing

I ran the integration test (script 06) and got this session summary: 1 enrolled, 5 rejected, 1 score saved, 1 score rejected, 1 GPA update. After I called `reset_session`, the second summary showed 0 for everything, so the reset works. The test saves a score of 87.3 for student 1010 in course 103, tries a bad score, and recalculates the GPA for 1010. The rejections matched the cases I set up to fail. The script ends with ROLLBACK, so I can run it again and the data goes back to normal.

I also checked the baseline from script 01 against R10. Student 1001 has 14 credits and 2,100,000 tuition, which is 14 x 150,000, and student 1010 has 0 credits and 0 tuition. Script 05 shows the same amounts as text, for example "RWF 2,100,000".

Script 07 showed REG_CONSTANTS_PKG, REG_UTIL_PKG, REGISTRAR_PKG and REPORT_PKG, with their bodies, all with STATUS = VALID. The dependency query shows what depends on REG_CONSTANTS_PKG and REG_UTIL_PKG, so if I change one of them I need to recompile the packages that use it. The list also had CALCULATE and SWAP_NUMBERS, but those are old objects from earlier work and not part of this module.

## Lessons learned

I learned that the specification is what other code can see and the body is hidden, which makes private helpers useful. Package variables stay alive for the session, which helped with the counters but meant I had to reset them before testing again. Order also matters: I had to compile the constants package first because everything else uses it. Overloading was easier than I expected and kept my code shorter.

## Challenges

In script 07 one of my queries gave an Oracle error saying the object did not exist. It happened because I used a name that is not in my schema. I checked the spelling, looked at the real names in `USER_OBJECTS`, and ran it again with the right one.
