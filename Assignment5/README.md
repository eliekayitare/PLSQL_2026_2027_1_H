# Assignment 5: Registrar Module 2.0 – Packages

**Course:** INSY 8311 – Database Development with PL/SQL
**Student Name:** Kwihangana Enock
**Student ID:** 20252SEN187
**Branch Name:** `20252SEN187_enock_kwihangana_assignment5`

## 1. Files and run order

Run the scripts in this order as the `lecturer` user on XEPDB1:

| Script | Phase | Content |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `REGISTRAR_LOG` + `REGISTRAR_LOG_SEQ` (created only if missing), tuition baseline, CS grade distribution, current standalone objects |
| `02_reg_constants_pkg.sql` | 1 | `reg_constants_pkg` (specification only) |
| `03_reg_util_pkg.sql` | 2 | `reg_util_pkg` + one SELECT that calls every function |
| `04_registrar_pkg.sql` | 3 | `registrar_pkg` + initialization proof + smoke test (rolled back) |
| `05_report_pkg.sql` | 4 | `report_pkg` + tuition comparison with the baseline, transcripts, course reports |
| `06_integration_test.sql` | 5 | Tests P1–P15 in one transaction, ends with `ROLLBACK` |
| `07_package_management.sql` | 5 | Package status and source lines, dependencies, `COMPILE BODY`, retiring the Assignment 4 objects |
| `20252SEN187_enock_kwihangana_assignment5.pdf` | – | Report: package code, screenshots, test table |

## 2. How the four packages depend on each other

```
reg_constants_pkg   (spec only, depends on nothing)
       ^
       |
reg_util_pkg        (body uses reg_constants_pkg)
       ^
       |
registrar_pkg       (body uses reg_constants_pkg and reg_util_pkg)
report_pkg          (body uses reg_constants_pkg and reg_util_pkg)
```

<!-- TODO (your words): explain why they must be created in this order,
     and what you saw in the USER_DEPENDENCIES query of 07. -->

## 3. Public and private elements

| Package | Public (in the specification) | Private (body only) |
|---|---|---|
| `reg_constants_pkg` | all `c_` constants | – |
| `reg_util_pkg` | `letter_grade`, `round_score`, `student_name` (2), `seats_left` (2), `format_rwf` | `c_currency` |
| `registrar_pkg` | `enroll_student` (2), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | `can_enroll`, `log_action`, `g_enrolled`, `g_rejected`, `g_scores_saved`, `g_scores_rejected`, `g_gpa_updates`, `g_session_start`, `g_semester` |
| `report_pkg` | `tuition_for_student`, `tuition_for_credits`, `student_transcript`, `course_report` | – |

<!-- TODO (your words): justify EACH private element - why should nobody
     outside the package call can_enroll / log_action directly, why are the
     counters private, why is c_currency not in the constants package? -->

## 4. Test results summary

<!-- TODO: say which tests matched the expected result and explain any
     that did not. The full table with the "Actual result" column is in
     the PDF. -->

## 5. README questions

### Question 1 – Why reg_constants_pkg has no body, and what must be recompiled if the tuition rate changes
<!-- TODO (your words) -->

### Question 2 – When the initialization section runs
<!-- TODO (your words): what you saw on the first call, the second call in
     the same session, and in a new connection. -->

### Question 3 – Counters after ROLLBACK
<!-- TODO (your words): what print_session_summary showed after ROLLBACK and
     before reset_session, and why. -->

### Question 4 – Body change vs specification change
<!-- TODO (your words): what you saw after ALTER PACKAGE registrar_pkg
     COMPILE BODY in 07, and why dependents stay VALID. -->

## 6. Challenges

<!-- TODO (your words): for example the 5 missing enrollment rows (IDs 8, 20,
     26, 50, 70) and how you found and fixed them, any compile errors, etc. -->

## 7. Lessons learned

<!-- TODO (your words) -->
