# Assignment 2: PL/SQL Fundamentals

**Student Name:** Blaise Bikorimana  
**Student ID:** 29112  
**Course:** INSY 8311 - Database Development with PL/SQL  

---

## Task A1 Reflection: Multitable JOIN Caution
**Question:** Why does joining `EMPLOYEES` and `COURSES` directly to `DEPARTMENTS` in a single query yield incorrect count results?

**Explanation:**  
If `EMPLOYEES` and `COURSES` are both joined directly to `DEPARTMENTS` in the same FROM/JOIN clause, SQL forms a Cartesian product (cross-product) between the matching employee rows and course rows for each department. For example, if Computer Science has 10 employees and 5 courses, joining them directly results in 10 × 5 = 50 rows. Aggregate functions like `COUNT()` or `SUM()` will then produce inflated figures (counting employees 5 times and courses 10 times). Using a `LEFT JOIN` for employees combined with a separate **correlated subquery** for courses avoids this product inflation.

---

## Approach & Implementation
- **Data Binding:** Used `%TYPE` and `%ROWTYPE` constructs across all tasks to ensure type compatibility with the underlying schema without hardcoding field types.
- **Control Structures:** Applied `IF/ELSIF/ELSE` and both simple/searched `CASE` constructs for conditional workflow logic.
- **Iteration:** Implemented explicit cursors combined with standard `LOOP`, `WHILE`, and `FOR` loops to process multi-row datasets.

---

## Lessons Learned & Challenges
- **Boolean Display in PL/SQL:** Re-confirmed that `DBMS_OUTPUT.PUT_LINE` cannot directly output PL/SQL `BOOLEAN` types; explicit conversion to string representation is required.
- **Cursor Lifecycle Management:** Paid close attention to `OPEN`, `FETCH`, `EXIT WHEN`, and `CLOSE` cycles in explicit cursors to avoid infinite loops or memory leaks.
- **Formatting:** Used `TO_CHAR` with format masks like `'999,999,999'` to produce clean presentation layouts.