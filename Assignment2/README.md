Assignment 2 :SQL and PL/SQL
Student Information

Student Name: Kibibi Consolee
Student ID: 20251SEN208

Task A1(a) Department Summary
Approach

I used a SELECT query to display each department together with the number of employees, total salary bill, average salary, and number of courses offered. I used a LEFT JOIN between the departments and employees tables so that departments without employees could still be included. I also used a correlated subquery to count the courses belonging to each department. Finally, I used GROUP BY and ORDER BY to organize the results.

Challenges

The main challenge was understanding how to combine employee aggregate functions with the department information while still including departments that have no employees. Another challenge was understanding how the correlated subquery could count courses for each individual department.

Lesson Learned

I learned how LEFT JOIN, aggregate functions, GROUP BY, and correlated subqueries can be combined to produce a complete department summary.

Task A1(b) Departments Over Budget
Approach

I grouped employees according to their departments and calculated the total salary bill for each department. I then compared the total salary bill with the department budget. I used the HAVING clause to display only departments where the total salary bill was greater than the budget. The amount over budget was calculated by subtracting the budget from the total salary bill.

Challenges

The main challenge was understanding why HAVING was needed instead of WHERE. Since the condition was based on the result of SUM(salary), it had to be applied after grouping.

Lesson Learned

I learned how HAVING can be used to filter grouped results and how aggregate calculations can be compared with another column such as a department budget.

Task B1 : Variables and DBMS_OUTPUT
Approach

I declared variables for the course name, number of credits, semester start date, and whether the course was a heavy course. I then assigned values to the variables and used an IF statement to determine whether the course was a heavy course. DBMS_OUTPUT.PUT_LINE was used to display the results.

Challenges

The challenge was working with different variable data types, especially the BOOLEAN variable. I also needed to convert the Boolean result into text before displaying it using DBMS_OUTPUT.

Lesson Learned

I learned how to declare and initialize PL/SQL variables and how to use DBMS_OUTPUT.PUT_LINE to display information.

Task B2 :SELECT INTO with %TYPE
Approach

I declared variables using %TYPE based on the columns of the courses table. I then used SELECT INTO to retrieve the course name, instructor, credits, and maximum number of students for course 110. An IF statement was used to check whether the course had limited seats.

Challenges

The main challenge was understanding how SELECT INTO works in PL/SQL and making sure the selected values were stored in the correct variables.

Lesson Learned

I learned that %TYPE allows a variable to use the same data type as an existing table column, which makes variable declarations easier and more consistent.

Task B3 : %ROWTYPE Employee Record
Approach

I used %ROWTYPE to create a variable capable of storing the complete employee record. I retrieved employee 22 using SELECT * INTO and then calculated the employee's complete years of service using the hire date. The employee's details were displayed using DBMS_OUTPUT.PUT_LINE.

Challenges

The challenge was understanding the difference between %TYPE and %ROWTYPE. I also had to understand how to calculate years of service from a date.

Lesson Learned

I learned that %ROWTYPE is useful when I need to work with an entire row from a database table instead of declaring every column separately.

Task C1 :Employee Salary and Commission
Approach

I retrieved the employee's first name, last name, salary, and commission using SELECT INTO. I calculated total potential earnings by adding the salary and commission. I then used IF, ELSIF, and ELSE to classify the employee based on commission and salary.

Challenges

The main challenge was handling a possible NULL commission value. I used NVL so that a missing commission would be treated as zero when calculating total earnings.

Lesson Learned

I learned how to use conditional statements together with calculations and how NVL can be used to handle null values.

Task C2 : Course Enrollment Availability
Approach

I retrieved the course name and maximum number of students for course 103. I then counted the students enrolled in that course. Using IF, ELSIF, and ELSE, I classified the course as full, having limited availability, or having seats available.

Challenges

The challenge was creating the correct conditions for the different levels of course availability, especially the condition where enrollment reaches 80% of the maximum capacity.

Lesson Learned

I learned how conditional statements can be used to classify database information according to calculated values.

Task C3 :Student Age and Enrollment Check
Approach

I retrieved the student's name and date of birth and calculated the student's age using the date of birth. I then used IF, ELSIF, and ELSE to classify the student as a minor, young adult, or adult. A separate query checked whether the student had enrolled in 2023.

Challenges

The challenge was calculating the student's age from the date of birth and correctly checking the enrollment year.

Lesson Learned

I learned how date functions can be used in PL/SQL to calculate information such as age and how database records can be checked for a particular year.

Task D1 :Searched CASE Grade Evaluation
Approach

I retrieved the score and stored grade for enrollment 5. I used a searched CASE statement to calculate a grade based on the student's score. I then compared the calculated grade with the stored grade using an IF statement.

Challenges

The challenge was arranging the score conditions in the correct order so that the appropriate grade would be assigned.

Lesson Learned

I learned how searched CASE statements can be used to classify values based on different conditions.

Task D2 :Department CASE Statements
Approach

I retrieved the Computer Science department and its budget. I used a simple CASE statement to determine the building code based on the department name. I also used a searched CASE statement to classify the department budget as high, medium, or low.

Challenges

The challenge was understanding the difference between a simple CASE and a searched CASE.

Lesson Learned

I learned that a simple CASE compares a value directly with possible values, while a searched CASE allows conditions such as greater than or equal to be evaluated.

Task D3 :Employee Rank and Promotion
Approach

I retrieved employee 14's name, job title, and salary. I used a searched CASE statement to determine the employee's rank based on the job title. I then used an IF condition to determine whether the employee met the promotion requirements.

Challenges

The challenge was combining string pattern matching with conditions for promotion eligibility.

Lesson Learned

I learned how LIKE and CASE can be used to classify employees and how multiple conditions can be combined using AND.

Task E1 :Basic LOOP: Course Credits
Approach

I started with course 101 and used a basic LOOP to process courses one by one. For each course, I added the credits to the total and calculated the cost using RWF 150,000 per credit. The loop continued until the total credits reached at least 15.

Challenges

The main challenge was understanding how a basic loop works and where the EXIT WHEN condition should be placed.

Lesson Learned

I learned how a basic PL/SQL loop can repeatedly process data until a specific condition is reached.

Task E2 :WHILE LOOP: Computer Science Report
Approach

I first counted the employees in the Computer Science department. I then used a WHILE LOOP to process each employee. During the loop, I calculated the total salary, counted high and low earners, and identified the highest-paid employee.

Challenges

The challenge was controlling the loop using a position counter and retrieving the correct employee for each position.

Lesson Learned

I learned how a WHILE LOOP can be used when the number of iterations depends on a condition and how several calculations can be performed during the loop.

Task E3 :Numeric FOR LOOP: Student Report
Approach

I used a numeric FOR LOOP to process student IDs from 1001 to 1010. For each student, I retrieved the student's name and GPA and counted their enrollments. I then used CASE statements to classify academic performance and course load. An exception was also included to handle students who were not found.

Challenges

The challenge was handling students who might not exist in the database while the loop was running. I also needed to understand how the numeric FOR LOOP automatically moves through the specified range.

Lesson Learned

I learned how numeric FOR LOOP works and how exception handling can prevent a missing record from stopping the entire process.

Task F1 : Combined Employee Analysis
Approach

I retrieved the complete record of employee 5 using %ROWTYPE. I calculated years of service and classified the employee using IF statements. I then assigned a pay grade using a CASE statement and determined whether a raise was recommended. Finally, I used a FOR LOOP to display other employees working in the same department.

Challenges

This was one of the more challenging tasks because it combined several PL/SQL concepts in one program. I needed to make sure that the calculations, conditions, CASE statement, and loop worked together correctly.

Lesson Learned

I learned how different PL/SQL concepts can be combined to create a more complete database program. I also learned how %ROWTYPE, conditions, CASE, calculations, and loops can work together.

Task G1 :SQL Comparison with E2
Approach

I created a normal SQL query to produce the Computer Science employee summary. The query calculated the total salary, number of high earners, number of low earners, and highest salary. The results could then be compared with the results produced by the PL/SQL solution in Task E2.

Challenges

The challenge was understanding how to produce similar results using SQL without using a procedural loop. I had to use aggregate functions and CASE expressions inside the SQL query.

Lesson Learned

I learned that SQL can sometimes perform calculations and classifications that might otherwise be done using PL/SQL loops. I also learned the importance of comparing results to verify that different approaches produce consistent information.

Overall Challenges

The main challenges I experienced throughout the assignment were understanding when to use different SQL and PL/SQL techniques, handling null values, working with dates, using %TYPE and %ROWTYPE, creating correct conditions, and controlling loops.

Some tasks were also challenging because several concepts had to be combined in the same PL/SQL block. For example, Task F1 combines record handling, date calculations, conditions, CASE, and a FOR LOOP.

Overall Lessons Learned

The assignment helped me improve my understanding of both SQL and PL/SQL. I learned how SQL can be used to retrieve and summarize information, while PL/SQL can add programming logic such as variables, conditions, calculations, loops, and exception handling.

I also learned that choosing the correct technique for a particular problem is important. For example, GROUP BY and HAVING are useful for grouped SQL results, while IF, CASE, and loops are useful when procedural processing is required.

Most importantly, I gained practical experience in writing, testing, and comparing database programs and became more familiar with how SQL and PL/SQL can be used to solve real database problems.

Tools Used
Oracle SQL
Oracle PL/SQL
Database tables for departments, employees, courses, students, and enrollments
DBMS_OUTPUT.PUT_LINE for displaying PL/SQL results
Conclusion

This assignment gave me practical experience in SQL and PL/SQL programming. By completing each task, I practiced different database concepts, including joins, aggregate functions, variables, SELECT INTO, %TYPE, %ROWTYPE, conditional statements, CASE statements, loops, calculations, and exception handling.

The assignment also helped me understand how different approaches can be used to solve similar database problems, as demonstrated by the comparison between the PL/SQL solution in Task E2 and the SQL solution in Task G1.

Overall, I improved my ability to analyze database problems and select appropriate SQL or PL/SQL techniques to solve them.