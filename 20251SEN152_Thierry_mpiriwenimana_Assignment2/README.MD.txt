Student: Thierry Mpiriwenimana
ID: 20251SEN152



Part A1: I created a department report showing the number of employees and total salaries. I used a LEFT JOIN so departments with no employees could still appear. I also used a correlated subquery to count courses without affecting the salary totals.

Part A2: I found departments where the total salaries were higher than their budgets. I used GROUP BY and HAVING to compare the salary total with the department budget.


Part B1: I practiced declaring variables such as VARCHAR2, NUMBER, and DATE. I also used IF-THEN-ELSE to display Boolean values because DBMS_OUTPUT cannot print them directly.

Part B2: I used %TYPE to make variables match table column data types. I also used SELECT INTO to get course information and display a warning when there were 25 or fewer seats.

Part B3: I used %ROWTYPE to store a complete employee record in one variable. I also calculated the employee's years of service using date functions.


Part C1: I used IF-THEN-ELSIF-ELSE to classify employees based on salary and commission. I used NVL() so that missing commission values would be treated as zero.

Part C2: I counted student registrations for each course and compared them with the course capacity. I then created alerts for courses that were 50% and 80% full.

Part C3: I calculated student ages using MONTHS_BETWEEN and TRUNC. I also checked their age group and whether they belonged to the 2023 cohort.


Part D1: I used CASE to convert scores into grades from A to F. I checked for NULL scores first.

Part D2: I used CASE to match departments with their building wings and to classify their budget levels.

Part D3: I used CASE and LIKE to identify job titles and assign seniority levels. I then checked the rank and salary for promotion eligibility.

Section E: Loops

Part E1: I used a basic LOOP to calculate course credits until they reached 15. I also handled missing course IDs using NO_DATA_FOUND.

Part E2: I used an explicit cursor and a WHILE loop to process employee records one by one.

Part E3: I used a FOR loop to check student IDs from 1001 to 1010. If an ID was missing, the program skipped it and continued.


Part F1: I combined the concepts I learned to create an employee profile. I used %ROWTYPE, salary grades, date calculations, and a cursor to compare the employee with others in the same department.

Part G1: I converted the cursor solution into a single SQL query. I used KEEP (DENSE_RANK LAST ORDER BY...) to find the highest-paid employee and their name.

