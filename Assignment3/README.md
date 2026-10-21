29800\_28754\_Assignment\_3





\--A1: High-Scoring Students Ranked

Approach:  We used RANK()  + GROUP BY + HAVING
We list the students whose average score is 85 or more, and we rank them with RANK(). Only graded enrollments are used.
Challenge: Understanding how RANK() handles ties: two students with the same average share a rank and the next rank is skipped (5, 5, 7 and not 5, 5, 6)



\--A2: Course Fill Rates with Classification

Approach: FOR loop + SELECT INTO with %TYPE
We use  FOR loop  which goes through the courses 101 to 115. For each one we read the course, count its enrollments, work out the fill rate, label it with CASE and count the labels with IF. Here we use no cursors.
Challenge: SELECT INTO must return exactly one row

Counting the enrollments inside the same SELECT with a subquery



\--B1: Mass UPDATE with Status Check

Approach: implicit cursor using SQL%FOUND and SQL%ROWCOUNT
One UPDATE marks the graded Mathematics enrollments as Completed. Right after it we check SQL%FOUND, print SQL%ROWCOUNT and finish with ROLLBACK.
Challenge: Writing the UPDATE with a WHERE condition and a subquery to find the Mathematics courses (no typed course IDs)







\--B2: DELETE with Status Checking

Approach: implicit cursor using SQL%NOTFOUND
DELETE removes one enrollment and SQL%NOTFOUND tells us if anything was deleted. One block runs two cases (a missing enrollment and an existing one) and rolls back after each.
Challenge: Running the same code twice with different values (we used a loop of two passes)
Lessons: SQL%ISOPEN is always FALSE because Oracle opens and closes the implicit cursor by itself





\--C1: Explicit Cursor with Cohort Report

Approach: explicit cursor (OPEN, FETCH, CLOSE) with %ROWTYPE, and exception handling
We printed a numbered list of the students of the 2024-09-01 cohort, best GPA first. The total and the average GPA are calculated inside the loop, without AVG.
Challenge: Closing the cursor in the EXCEPTION section in case of an error


\--C2: Cursor Attributes (%ISOPEN, %ROWCOUNT)

Approach: explicit cursor with %ISOPEN and %ROWCOUNT, and an early exit
We fetch the top 5 earners. %ROWCOUNT numbers the lines and stops the loop, and %ISOPEN shows the state of the cursor before OPEN, after OPEN and after CLOSE.
Challenge: %ISOPEN is always FALSE for implicit cursors





\--D1: Parameterised Cursor FOR Loop

Approach: cursor with a parameter (p\_course\_id) read with a cursor FOR loop
We printed a roster for courses 101, 103 and 110 with one cursor. For every course we show the students, how many are graded and the average of the graded scores. Ungraded students show Not graded.
Challenge: Using the same cursor for three different courses in nested FOR loops





\--D2: Nested Cursors with Two Parameters

Approach: nested cursors with two parameters (p\_department and p\_min\_salary)
For each department we find the average salary, then a second cursor lists the employees who earn more than that average.
Challenge: Passing two values from the outer loop into the inner cursor







\--E1: REF CURSOR (Dynamic Binding)

Approach: SYS\_REFCURSOR opened for a different query depending on the user's choice
All three queries are inside one block. The user types 1, 2 or 3 and only the chosen query is opened (HONOURS, PROBATION or NEW\_INTAKE). One common loop prints the rows. Any other choice prints Unknown report type.




\--F1: FOR UPDATE and WHERE CURRENT OF

Approach: FOR UPDATE (locking) and WHERE CURRENT OF (safe update of the fetched row)
We curve the scores of course 101: scores below 80 get 3 more points (never above 100), the grade is recalculated, and we finish with ROLLBACK.




--G1: Integration Challenge (Everything Combined)

Approach: explicit outer cursor + parameterised inner cursor + two passes, with no aggregate queries
A performance report for each Computer Science course. The inner cursor is read twice: first to collect the counts, min, max and average, then to list the students below the average. At the end we print a summary with the best course.




BELOW ARE THE OUTPUTS THAT WE GOT ON EACH QUESTION IN SUMMARY

* A1: a ranked list of 26 students, all with an average of 85 or more. Ties share a rank (for example 5, 5, 7).
* A2: 15 lines, one per course, and the totals: 11 Low Demand, 4 Moderate Demand, 0 High Demand.
* B1: 8 enrollment(s) marked as Completed, then Changes rolled back.
* B2: one block that runs twice. Run 1 (student 1050, course 999) says No enrollment found. Run 2 (student 1050, course 105) is meant to say Enrollment removed when that enrollment exists in the database.
* C1: a numbered list of the 12 students of the 2024-09-01 cohort, then Total students: 12 and Average GPA of the cohort: 3.71.
* C2: cursor state CLOSED, then OPEN, the 5 best paid employees (Amy Professor first with 102,000.00), Rows fetched (%ROWCOUNT): 5, then CLOSED again.
* D1: three rosters (CS101, CS202 and CS501) with students, graded count and average.
* D2: one block per department with the average salary and the employees above it. English prints No staff in this department.
* E1: the report you chose. Choice 1 gives 17 honours students. An unknown choice prints Unknown report type.
* F1: each curved score printed as old score (grade) -> new score (grade), the number of enrollments curved, then Changes rolled back.
* G1: a report for the 10 Computer Science courses. At the end the summary shows CS501 as the highest average (93.75).







