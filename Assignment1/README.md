# Assignment 1 - SQL Mastery (INSY 8311)

**Student:kibibi consolee ID:20251SEN208

## Contents of this folder

| File | Description |
|------|-------------|
| `STUDENTID_FIRSTNAME_LASTNAME_assignment1.sql` | All solutions (A1-F1). Every query is preceded by a comment explaining its logic. |
| `STUDENTID_FIRSTNAME_LASTNAME_assignment1.pdf` | Report: each task, the query, and its output. |
| `readme.md` | This file. |

## How to run

1. Connect to `XEPDB1` as the `lecturer` user (schema from the install/config guide).
2. Run `STUDENTID_FIRSTNAME_LASTNAME_assignment1.sql` top to bottom (SQL Developer: *Run Script*, F5).
3. **Run it once.** Section E changes data (5% raise, deleted enrollments, new column), so
   running the script a second time would apply the raise again and `ALTER TABLE` would fail
   because `advisor_id` already exists.

## Approach and key decisions

* **Set-based SQL only.** No loops, cursors or PL/SQL.
* **Nothing hardcoded that can be derived.** For example, D1 finds the CS202 `course_id` with a
  subquery instead of typing `103`.
* **Outer joins where the task needs "all rows".** B2 (courses with zero enrollments), C2
  (courses with no matching department), C3 (employees without a manager) and C5 (departments
  without a manager) use `LEFT JOIN`.
* **`'No Manager'` via `CASE`, not `NVL`.** In Oracle, `NULL || ' ' || NULL` yields a single space
  (not NULL), so `NVL` on the concatenation would silently fail.
* **Anti-join (C4) and `NOT IN` (D4)** both return **0 rows** with the supplied data, which is
  correct: every student and every course has at least one enrollment.
* **B1** starts from `DEPARTMENTS` so *English* (no employees) is listed with a NULL average
  rather than being dropped.
* **E3** includes the preview `SELECT` (5 rows) with the same `WHERE` clause as the `DELETE`.
* **E4** `honor_roll` view is created with `CREATE OR REPLACE`, followed by `SELECT * FROM honor_roll;`.

## Data quality note

If the data was loaded by copying `starter_sql_commands.sql` from a PDF/Word file, a few string
values may contain a hidden line break (for example employee 3 has department
`'Computer<newline>Science'`). Such a row will not match `'Computer Science'` in joins and
counts. Check with:

```sql
SELECT employee_id, department FROM employees WHERE department LIKE '%' || CHR(10) || '%' OR department LIKE '%' || CHR(13) || '%';
```

The outputs in the PDF report were produced with clean values (department = `Computer Science`).

## Git workflow followed

```bash
git clone <class-repo-url>
cd <class-repo>
git checkout -b STUDENTID_FIRSTNAME_LASTNAME_assignment1
mkdir Assignment1        # add the .sql, .pdf and readme.md here
git add Assignment1
git commit -m "Add Section A solutions"      # commit incrementally
git push -u origin STUDENTID_FIRSTNAME_LASTNAME_assignment1

