# Assignment 5 – Registrar Module 2.0

**Student:** Cyuzuzo Nyayiha Arsene  
**Student ID:** 20251SEN176  
**Course:** INSY 8311 – Database Development with PL/SQL

> README STARTER: Please replace the bracketed notes with your own words and observations before submitting. The assignment requires an original README.

## What this project does

[In 2–3 short sentences, explain what you built and what the four packages do.]

## Requirements

- Oracle Database with the lecturer's lab schema already installed.
- Oracle SQL Developer, connected as the schema owner (LECTURER in my tests).
- Existing tables: STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS.
- Enable DBMS Output to see printed messages.

## How to run

Open the `Assignment5` folder. Run the SQL files **in this order**, using SQL Developer's **Run Script (F5)**:

1. `01_setup_and_baseline.sql` – creates the log table and sequence if missing, then shows baseline data.
2. `02_reg_constants_pkg.sql` – creates the constants package and tests the constants.
3. `03_reg_util_pkg.sql` – creates shared utility functions and runs the SELECT test.
4. `04_registrar_pkg.sql` – creates the registrar package with enrollment, score, GPA, and session features.
5. `05_report_pkg.sql` – creates the reporting package and tests tuition and reports.
6. `06_integration_test.sql` – runs the integration tests. Check that the script finishes with `ROLLBACK` and baseline verification.
7. `07_package_management.sql` – checks status/dependencies and recompiles the package body. **Warning:** its DROP statements permanently remove old standalone Assignment 4 routines; review this section before running, and run it only after the other scripts.

**Important:** A deliberate P14 call to the private function `registrar_pkg.can_enroll` should remain commented out in the final runnable test script. Its error belongs in a screenshot, not in normal execution.

## What I tested

[Write a few simple sentences describing the tests you personally ran. Refer to your own screenshots.]

## Questions required by the assignment

**1. Why does the constants package have no body? What happens if the tuition rate changes?**  
[Answer in your own words.]

**2. When does package initialization run? What happened on the second call in the same session and in a new session?**  
[Describe what you observed.]

**3. Why did ROLLBACK not reset package session counters?**  
[Describe your observed counter output and explanation.]

**4. What is the difference between changing a package body and changing its specification for dependent objects?**  
[Answer in your own words.]

## Evidence

See the PDF report named after my Assignment 5 branch. [Add your screenshot references and brief observations.]

## Submission

Push the `Assignment5` folder to the dedicated Assignment 5 branch in the class repository. Do not push to `main` or open a merge pull request.
