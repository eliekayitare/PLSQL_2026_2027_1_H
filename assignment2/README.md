# Assignment 2: PL/SQL Fundamentals (Variables, Conditions, and Loops)

**Course:** INSY 8311 - Database Development with PL/SQL  
**Student Name:**kwihangana enock
**Student ID:** 20252SEN187  
**Branch Name:** `20252SEN187_enock_kwihangana_assignment2`


## 1. Approach & Implementation

For this assignment, I built a series of PL/SQL anonymous blocks to practice core  concepts in Oracle database development:

* Used `%TYPE` and `%ROWTYPE` for variable declarations to keep data types dynamically tied to the schema instead of hardcoding them.
* Implemented `IF/ELSIF/ELSE` and `CASE` structures to handle conditional decision-making (such as grade conversions, employee pay tiers, and course availability).
* Worked with `LOOP`, `WHILE`, and `FOR` constructs to iterate through records, calculate running totals, and format structured reports with `DBMS_OUTPUT.PUT_LINE`.

---

## 2. Task A1: Why Joining EMPLOYEES and COURSES Gives Wrong Counts

Joining `DEPARTMENTS` directly with both `EMPLOYEES` and `COURSES` in a single query creates a Cartesian product (fan-out effect) between the employee and course records. Because every employee gets paired with every course under the same department, aggregate functions like `COUNT()` and `SUM()` produce heavily inflated numbers. To get accurate counts, employees and courses should either be aggregated separately using subqueries or joined in isolated queries.

---

## 3. Challenges & How I Solved Them

* **Plural vs. Singular Table Names (`PLS-00201`):** I hit an early compilation error when declaring variables like `enrollment.score%TYPE` because the actual table name in the schema is plural (`enrollments`). Updating the variable declarations to match the database table fixed it.
* **Printing Booleans in PL/SQL:** I realized `DBMS_OUTPUT.PUT_LINE` can't print `BOOLEAN` values directly. I added simple conditional checks (`IF v_bool THEN 'TRUE' ELSE 'FALSE'`) to convert them to strings before printing.
* **Loop Boundary Logic:** Setting up the explicit `WHILE` loop for department reports required double-checking cursor fetch state and counter increments so I didn't end up with off-by-one errors or duplicate rows.

---

## 4. Lessons Learned

* **SQL vs. PL/SQL:** Plain SQL is faster and cleaner for straight data aggregation. PL/SQL shines when you need multi-step logic, custom branching, or formatted reporting.
* **Data Integrity:** Using `%TYPE` and `%ROWTYPE` saves time and prevents code from breaking if column data types change in the underlying tables.

```

```