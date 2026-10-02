# 📘 Assignment 2: PL/SQL Control Structures

👤 **Name:** Your Name
🆔 **Student ID:** Your ID
🗄️ **Database:** XEPDB1 (user `lecturer`)
🌿 **Branch:** `studentid_firstname_lastname_assignment2`

---

## 📂 Files in this folder

| File | Section | What it covers |
|------|---------|----------------|
| `A_sql_recap.sql` | A | Plain SQL: department overview and over-budget query |
| `B_variables.sql` | B | Variables, `%TYPE`, `%ROWTYPE`, `DBMS_OUTPUT` |
| `C_if_elsif.sql` | C | `IF / ELSIF / ELSE` conditions |
| `D_case.sql` | D | Searched and simple `CASE`, `CASE` expressions |
| `E_loops.sql` | E | Basic `LOOP`, `WHILE`, and `FOR` loops |
| `F_combined.sql` | F | Employee profile report combining B to E |
| `G_sql_vs_plsql.sql` | G | Plain SQL equivalent of the E2 report |
| `report.pdf` | All | Code, output screenshots, E2 vs G1 comparison |

---

## ▶️ How to run

1. 🔌 Open SQL Developer and connect to the `assignment1` connection (XEPDB1).
2. 📄 Open a section file.
3. ▶️ Press **F5** (Run Script). Each file starts with `SET SERVEROUTPUT ON`, so the printed output shows in the **Script Output** panel.
4. 🔁 Repeat for each section, A to G.

---

## ❓ A1: Why joining EMPLOYEES and COURSES to DEPARTMENTS in one query gives wrong counts

EMPLOYEES and COURSES both link to DEPARTMENTS one-to-many, so joining both in the same query pairs every employee in a department with every course in that department. A department with 4 employees and 3 courses produces 12 rows, which inflates `COUNT(employees)` and `COUNT(courses)`, and `SUM(salary)` repeats each salary
