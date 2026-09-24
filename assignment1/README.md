# Assignment 1 - Nkurunziza Umberto Andy (29815)
SQL solutions (sections A-F) and PDF report.

# Database Development with PL/SQL — Assignment 1 🎓

Hey there! Welcome to my repository for Assignment 1. If you're grading this or checking out the code, this README gives you a quick tour of what's inside, how everything is structured, and the strict rules we had to follow to keep things working smoothly.

---

## 🧭 Ground Rules We Followed
Before diving into the tasks, our professor set down some hard-and-fast rules to keep us honest and ensure our queries were production-ready:
1. **Real Execution:** Every single query had to run cleanly and error-free against our standard schema (50 students, 15 courses, around 90 enrollments, 40 employees, and 6 departments). No dummy placeholders!
2. **Exact Output Columns:** When a task asked for specific columns (like names or counts), we returned *only* those columns with proper aliases—no dumping whole rows unless explicitly asked.
3. **Zero Hardcoding:** If a task asked for "the student with the highest GPA," we couldn't just type `student_id = 1001`. We had to write the SQL logic to find it dynamically.
4. **Technique Compliance:** If a task specified *"using a join"* or *"using a subquery"*, we used that exact technique. Solving it another way meant losing precious points.
5. **Commented Intent:** Every query includes comments explaining *why* we wrote it that way—no silent, unexplained code blocks allowed!
6. **Branch Safety:** A golden rule of this workflow: pushing straight to `main` results in an automatic zero. Everything lives safely in its designated feature branch.

---

## 📋 Task Breakdown & What We Covered (100 Points Total)

Here is a summary of the sections included in this assignment:

* **Section A: Filtering, Sorting, and Expressions (15 pts)**
  * Focused on basic `WHERE` clauses, sorting (`ORDER BY`), custom categorical logic via `CASE` statements, and domain-specific string/date filtering (`@email.com` on or after Jan 1, 2024).
* **Section B: Aggregation and Grouping (20 pts)**
  * Handled departmental average salaries (rounded to 2 decimal places), enrollment counts including empty courses (`LEFT JOIN` + `COUNT`), `HAVING` filters for courses with >5 students, student score averages, and global GPA statistics (`MAX`, `MIN`, `AVG`).
* **Section C: Joins (25 pts)**
  * Covered inner joins across three tables for enrollments, department budget mapping, self-joins on the `employees` table to pair staff with their managers (handling top bosses with `'No Manager'`), identifying unenrolled students using `LEFT JOIN` filters, and rolling up departmental summaries.
* **Section D: Subqueries (20 pts)**
  * Explored nested subqueries for finding students in specific courses (`CS202`), correlated subqueries to evaluate course averages against the institutional average, department-level salary peaks, and finding un-enrolled courses using `IN` / `MINUS` logic.
* **Section E: Data Definition & Manipulation (15 pts)**
  * Involved creating safety backups (`_bak`), adding an `advisor_id` foreign key constraint to the `students` table via `ALTER TABLE`, executing a 5% salary raise update for the Engineering department, previewing and deleting specific low-scoring active enrollments, and setting up an `honor_roll` view.
* **Section F: Bonus Extra Credit (up to 5 pts)**
  * Utilized window functions (`RANK()` / `DENSE_RANK()`) with `PARTITION BY enrollment_date` to rank students by GPA inside their respective enrollment cohorts.

---

## 🚀 How to Run the Scripts
If you want to execute or test these queries yourself:
1. Open up **Oracle SQL Developer** and connect to your lab workspace (e.g., container `XEPDB1`).
2. Open the accompanying `.sql` script file in your workspace.
3. Run Sections A through D and F freely. 
4. *Heads up:* Section E contains data mutation statements (`UPDATE`, `DELETE`, `ALTER TABLE`) that alter the database state, so make sure your backup tables are active if you're testing live!

Thanks for stopping by, and happy querying! 💻✨
