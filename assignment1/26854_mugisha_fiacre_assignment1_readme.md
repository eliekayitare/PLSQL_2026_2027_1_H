# INSY 8311 – Database Development with PL/SQL

## Assignment 1: SQL Mastery

### Student Information

* **Name:** Fiacre Mugisha
* **Student ID:** 26854
* **Course:** INSY 8311 – Database Development with PL/SQL
* **Assignment:** Assignment 1 – SQL Mastery
* **Database:** Oracle Database – XEPDB1

---

# 1. Introduction

This assignment was about practicing SQL using the database provided for the course. I worked with tables such as `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS`.

The different questions helped me practice filtering and sorting data, using aggregate functions, joining tables, working with subqueries, modifying data, creating views, and using a window function.

I also ran the queries in my Oracle database and looked at the results to understand how each query worked.

---

# 2. Objectives

The main objectives of this assignment were to:

* Practice filtering and sorting data.
* Use `CASE` statements.
* Work with aggregate functions such as `AVG()`, `COUNT()`, `MAX()`, and `MIN()`.
* Understand `GROUP BY` and `HAVING`.
* Practice different types of joins.
* Use subqueries to retrieve information.
* Modify tables using `ALTER TABLE`.
* Update and delete records.
* Create and test a view.
* Use the `RANK()` window function.

---

# 3. Section A: Filtering, Sorting, and Expressions

## A1

Here, I needed to find students whose GPA was 3.5 or higher and sort them from the highest GPA to the lowest.

I used the `WHERE` condition to select the students and `ORDER BY gpa DESC` to arrange the results.

**Output:**
The script output showed **25 rows**. The first student was **Emma Davis**, while the last was **Amy King**.

---

## A2

Here, I needed to find the 4-credit courses offered by the Computer Science department.

I used the department and credit conditions to filter the courses and displayed the course name, course code, and instructor.

**Output:**
The script output showed **5 rows**, from **Database Management System to Machine Learning**. The columns displayed were **course name, course code, and instructor**.

---

## A3

For this question, I used a `CASE` statement to determine the academic standing of each student based on their GPA.

Students with a GPA of 3.7 or above were classified as **Honors**, those between 3.0 and 3.69 as **Good**, and those below 3.0 as **Probation**.

**Output:**
The script output showed **50 rows**, from **Kate Thomas to Paul Thompson**. The columns displayed were **student name, GPA, and standing**.

---

## A4

Here, I needed to find students whose email address uses the `email.com` domain and who enrolled on or after 1-JAN-2024.

I used `LIKE` to check the email domain and the `enrollment_date` column from the `STUDENTS` table for the date condition.

**Output:**
The script output showed **25 rows**, from **Carol White to Sophia Evans**, with columns showing the **student name and enrollment date**.

---

# 4. Section B: Aggregation and Grouping

## B1

For B1, I needed to calculate the average salary for employees in each department.

I joined the department and employee information, used `AVG()` to calculate the average salary, and `ROUND()` to display the result to two decimal places. I then sorted the departments by average salary from highest to lowest.

**Output:**
The script output showed **5 rows**, from **Mathematics to Business**, with columns showing the **department name and average salary**.

---

## B2

Here, I needed to show every course together with the number of students enrolled in it, including courses that had no enrollments.

I used a `LEFT JOIN` between `COURSES` and `ENROLLMENTS`. This allows courses with zero enrollments to remain in the result.

**Output:**
The script output showed **15 rows**, from **Introduction to Programming to Introduction to Psychology**, with columns showing the **course name and enrollment count**.

---

## B3

For B3, I needed to find courses that had more than five enrollments.

I used `GROUP BY` to group the enrollments by course and `HAVING` to filter the courses whose enrollment count was greater than five.

**Output:**
The script output showed **5 rows**, with columns showing the **course name and enrollment count**.

---

## B4

Here, I calculated the average score for each student.

I joined the students with their enrollment records and used `WHERE e.score IS NOT NULL` so that NULL scores would not affect the calculation. I then used `AVG()` and rounded the result to one decimal place.

**Output:**
The script output showed **47 rows**, from **Alice Johnson to Xander Morris**, with columns showing the **student name and average score**.

---

## B5

For B5, I needed to find the highest, lowest, and average GPA of all students.

I used `MAX()` for the highest GPA, `MIN()` for the lowest GPA, and `AVG()` for the average GPA.

**Output:**
The script output showed **1 row**, with columns showing the **highest GPA, lowest GPA, and average GPA**.

---

# 5. Section C: Joins

## C1

Here, I needed to display each enrollment together with the student's full name, course name, and grade.

I used inner joins between the `STUDENTS`, `ENROLLMENTS`, and `COURSES` tables to connect the information.

**Output:**
The script output showed **70 rows**, from **Alice Johnson to Xander Morris**, with columns showing the **student name, course name, and grade**.

---

## C2

For C2, I needed to show every course together with the budget of the department that offers it.

I used a `LEFT JOIN` between `COURSES` and `DEPARTMENTS`, matching the course department with the department name.

**Output:**
The script output showed **15 rows**, from **Introduction to Programming to English Composition**, with columns showing the **course name and budget**.

---

## C3

Here, I needed to show each employee together with their manager.

I used a self-join on the `EMPLOYEES` table because both the employee and manager information are stored in the same table. I also used `NVL()` to show `No Manager` where an employee does not have a manager.

**Output:**
The script output showed **40 rows**, from **Sarah Developer to Tina Professor**, with columns showing the **employee name and manager name**.

---

## C4

For C4, I needed to find students who have no enrollments.

I used a `LEFT JOIN` between `STUDENTS` and `ENROLLMENTS` and then checked for NULL enrollment records.

**Output:**
The script output showed **3 rows**, from **Jack to Nick**, with columns showing the **first name and last name**.

---

## C5

Here, I needed to show every department together with its manager and the number of employees in that department.

I joined the `DEPARTMENTS` and `EMPLOYEES` tables to get the manager information and employee count. I used `GROUP BY` to keep one result for each department.

**Output:**
The script output showed **6 rows**, from **Computer Science to English**, with columns showing the **department name, manager name, and employee count**.

---

# 6. Section D: Subqueries

## D1

For D1, I needed to find students who were enrolled in **PL/SQL Programming (CS202)**.

I used a subquery to first find the course ID for `CS202`, and then used another subquery to find the students connected to that course.

**Output:**
The script output showed **9 rows**, from **Alice Johnson to Vince Stewart**, with columns showing the **first name and last name**.

---

## D2

Here, I needed to find courses whose average enrollment score was higher than the overall average score.

I used a correlated subquery to calculate the average score for each course and another subquery to calculate the overall average.

**Output:**
The script output showed **7 rows**, from **Database Management System to English Composition**, with the **course name** displayed.

---

## D3

For D3, I needed to find the employee or employees with the highest salary in their own department.

I used a correlated subquery to find the maximum salary in each employee's department and then compared it with the employee's salary.

**Output:**
The script output showed **5 rows**, from **Chris to Tina**, with columns showing the **first name, last name, department, and salary**.

---

## D4

For D4, I needed to find courses that have never had an enrollment.

I used `NOT IN` together with a subquery that checks the course IDs appearing in the `ENROLLMENTS` table.

This allows me to identify courses that do not have any enrollment records.

---

# 7. Section E: Data Definition & Manipulation

## E1

For E1, I needed to add an `advisor_id` column to the `STUDENTS` table.

I used `ALTER TABLE` to add the column and then created a foreign key connecting `advisor_id` to `EMPLOYEES(employee_id)`.

---

## E2

For E2, I needed to increase the salary of every employee in the Engineering department by 5%.

I used an `UPDATE` statement and multiplied the current salary by `1.05`.

This applies the 5% increase only to employees whose department is Engineering.

---

## E3

For E3, I needed to remove enrollments where the status was `Active`, the grade was `C`, and the score was below 73.

Before running the `DELETE`, I used a `SELECT` statement with the same conditions to see which records would be affected.

After checking those records, the `DELETE` statement was used to remove them.

---

## E4

For E4, I needed to create a view called `honor_roll`.

The view contains the full name, GPA, and enrollment date of students whose GPA is 3.7 or higher.

After creating the view, `SELECT * FROM honor_roll` can be used to check the information stored in the view.

---

# 8. Section F: Bonus

## F1

For the bonus question, I used the `RANK()` window function to rank students according to their GPA within their enrollment-date cohort.

I used `PARTITION BY enrollment_date` so that students with the same enrollment date were ranked together.

**Output:**
The script output showed **50 rows**, from **Sarah Robinson to Quinn Garcia**, with columns showing the **student name, enrollment date, GPA, and cohort rank**.

---

# 9. Challenges & Fixes

While working on the assignment, I came across a few parts that needed more attention.

One of the main things I had to understand was the difference between the types of joins. For example, B2 required courses with zero enrollments to appear, so I used a `LEFT JOIN`.

I also had to understand the difference between `WHERE` and `HAVING`. `WHERE` was used to filter individual records, while `HAVING` was useful for filtering grouped results.

The subqueries in Section D also required some careful thinking, especially the correlated subqueries where the inner query depends on the current row of the outer query.

Another thing I paid attention to was NULL values. For example, I used `NVL()` in C3 to display `No Manager` instead of leaving the value as NULL.

For E3, I made sure to run the SELECT query before the DELETE so I could see which records matched the conditions before removing them.

---

# 10. Conclusion

This assignment gave me practical experience with SQL and helped me understand how different SQL commands work together.

I practiced filtering, sorting, aggregate functions, grouping, joins, subqueries, updating and deleting data, creating views, and using the `RANK()` function.

Running the queries and looking at the actual results also helped me understand the difference between just writing SQL and checking whether the query gives the expected output.

Overall, the assignment improved my confidence in working with Oracle SQL and gave me a better foundation for the PL/SQL topics that follow.
