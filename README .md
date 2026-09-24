# README: How I Did My SQL Assignment

**Student:** Christian KARURANGA (27839)
**Tool:** Oracle SQL Developer (`lecturer` worksheet)

Every item below has 2 short lines in easy English: what I used, and why.

---

## My files

**27839_Christian_KARURANGA.docx**
- I used a Word file because it makes one place for the queries and the screenshots.
- I used it as my main work because it makes it easy to hand in.

**27839_Christian_KARURANGA.sql**
- I used a .sql file because it makes all the queries run again in SQL Developer.
- I used comments (`--`) because it makes each query explain itself in 2 easy lines.

**27839_Christian_KARURANGA_explained.pdf**
- I used a PDF because it makes the document look the same on every computer.
- I made it black and white because it makes it clean and easy to print.

---

## Part 1: The steps I followed

**Step 1. Open the `lecturer` worksheet**
- I used the worksheet because it makes one clear place to type and run my queries.
- I used one worksheet for everything because it makes my work easy to find.

**Step 2. Run each query with Ctrl+Enter**
- I used Ctrl+Enter because it makes SQL Developer run only the one query I selected.
- I ran A to D and F first because it makes them safe (they only read data).

**Step 3. Take a screenshot of each result**
- I used a screenshot because it makes proof that the query worked.
- I put the screenshot under each query because it makes the answer easy to check.

**Step 4. Be careful with Section E (E1 to E4)**
- I used a preview SELECT before every DELETE because it makes me see which rows will go.
- I used COMMIT last because it makes my changes permanent only after I check them.

**Step 5. Add the 2-line explanations**
- I used the words "I used this because it makes that" because it makes every line easy to understand.
- I wrote only 2 lines for each query because it makes the explanation short and clear.

**Step 6. Make it black and white**
- I made the text and the screenshots black and white because it makes the document clean.
- I kept the SQL the same because it makes sure the answers do not change.

---

## Part 2: How I did each query

### Section A: Filtering, sorting, and expressions

**A1. Students with GPA 3.5 or higher**
- I used WHERE gpa >= 3.5 because it makes the result show only students with a high GPA.
- I used ORDER BY gpa DESC because it makes the best GPA come first.

**A2. Four-credit Computer Science courses**
- I used WHERE with AND because it makes both rules true at the same time.
- I used department = 'Computer Science' and credits = 4 because it makes the list small and exact.

**A3. Student standing using CASE**
- I used CASE because it makes a new word (Honors, Good, or Probation) from the GPA number.
- I used AS standing because it makes the new column have a clear name.

**A4. Students with email.com addresses enrolled on or after January 1, 2024**
- I used SUBSTR and INSTR because it makes the text after the @ sign easy to cut out.
- I used LOWER and DATE '2024-01-01' because it makes the match ignore capital letters and check the date.

### Section B: Aggregation and grouping

**B1. Average salary by department**
- I used AVG and GROUP BY because it makes one average salary for each department.
- I used ROUND(..., 2) because it makes the number show only 2 decimal places.

**B2. Enrollment count for every course, including courses with none**
- I used LEFT JOIN because it makes every course show, even if nobody joined it.
- I used COUNT(e.enrollment_id) because it makes empty courses show 0, not 1.

**B3. Courses with more than five enrollments**
- I used HAVING because it makes the filter work after the counting is done.
- I used JOIN (not LEFT JOIN) because it makes only courses with enrollments appear.

**B4. Average non-NULL score per student**
- I used WHERE e.score IS NOT NULL because it makes empty scores get skipped.
- I used || ' ' || because it makes first name and last name join into one full name.

**B5. Highest, lowest, and average GPA**
- I used MAX, MIN, and AVG because it makes the top, bottom, and middle GPA in one row.
- I used ROUND because it makes the average GPA short and neat.

### Section C: Joins

**C1. Each enrollment with student, course, and grade**
- I used INNER JOIN because it makes only rows that match in all tables show up.
- I used two joins because it makes student name, course name, and grade appear together.

**C2. Every course and its department budget, if matched**
- I used LEFT JOIN because it makes every course show, even with no matching department.
- I used ON d.department_name = c.department because it makes each course find its budget.

**C3. Employees and their managers**
- I used a self join (employees twice) because it makes an employee find their manager in the same table.
- I used NVL because it makes 'No Manager' show when the manager is empty.

**C4. Students with no enrollments, using a join**
- I used LEFT JOIN because it makes all students show, even those with no enrollment.
- I used WHERE e.enrollment_id IS NULL because it makes only the students with no match stay.

**C5. Each department, manager, and employee count**
- I used two LEFT JOINs because it makes the manager and the employees connect to each department.
- I used COUNT and GROUP BY because it makes one row per department with its number of employees.

### Section D: Subqueries

**D1. Students enrolled in PL/SQL Programming (CS202)**
- I used IN with subqueries because it makes the query go step by step: course, then enrollments, then students.
- I used course_code = 'CS202' because it makes the search start from the right course.

**D2. Courses whose average score is above the overall average**
- I used a subquery for each course average because it makes every course get its own average score.
- I used a second subquery for the overall average because it makes a fair number to compare with.

**D3. Employees with the highest salary in their department**
- I used a correlated subquery because it makes the MAX salary be found for each employee's own department.
- I used salary = MAX(...) because it makes only the top earner in each department stay.

**D4. Courses that have never had an enrollment**
- I used MINUS because it makes all course IDs lose the ones that appear in enrollments.
- I used IN because it makes the main query keep only those left-over courses.

### Section E: Data definition and manipulation

> **Warning:** These statements CHANGE the database. I ran them only when I was ready.

**E1. Add advisor_id with a reference to employees**
- I used ALTER TABLE ... ADD because it makes a new column appear in the students table.
- I used REFERENCES employees(employee_id) because it makes sure an advisor must be a real employee.

**E2. Raise Engineering salaries by 5%**
- I used UPDATE with salary * 1.05 because it makes each salary 5% bigger.
- I used WHERE department = 'Engineering' because it makes only Engineering employees change.

**E2 check. Look at the new salaries**
- I used SELECT after the UPDATE because it makes me see the new salaries.
- I used the same WHERE because it makes sure I look at the same rows I changed.

**E3 step 1. Preview the rows**
- I used SELECT first because it makes me see the rows before I delete them.
- I used the same WHERE rules as the DELETE because it makes the preview match exactly.

**E3 step 2. Delete the rows**
- I used DELETE because it makes the matching enrollments go away.
- I used a strong WHERE because it makes sure no other rows are deleted.

**E3 step 3. Save the changes**
- I used COMMIT because it makes my changes permanent in the database.
- I ran it last because it makes me check everything before saving.

**E4 step 1. Create the honor roll view**
- I used CREATE OR REPLACE VIEW because it makes a saved query that acts like a small table.
- I used WHERE gpa >= 3.7 because it makes the view hold only honor students.

**E4 step 2. Query the honor roll view**
- I used ORDER BY gpa DESC here because it makes the best GPA come first.
- I put ORDER BY in this query (not the view) because Oracle views do not promise any row order.

### Section F: Bonus window function

**F1. Rank students by GPA within each enrollment date**
- I used RANK() OVER because it makes a rank number for each student without hiding any rows.
- I used PARTITION BY enrollment_date because it makes the ranking start again for each date.

---

## Part 3: Quick tips for me

**Run one query at a time**
- I used Ctrl+Enter on one query because it makes the results easy to read.
- I did not run the whole file at once because it makes Section E safe.

**Check before I change data**
- I used SELECT before UPDATE and DELETE because it makes me see what will change.
- I used COMMIT only at the end because it makes me save only when I am sure.
