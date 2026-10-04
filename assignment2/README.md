# INSY 8311 – Assignment 2: PL/SQL Fundamentals

**Student:** Clauvine Chrissie IRAKOZE KAYITESI  
**Student ID:** 20251SEN068  
**SQL File:** `20251SEN068_clauvine_chrissie_irakoze_kayitesi_assignment2.sql`  

## What the Script Contains

- **A1:** SQL recap – department summary and departments over budget
- **B1–B3:** Variables, `DBMS_OUTPUT`, `%TYPE`, and `%ROWTYPE`
- **C1–C3:** Decisions using `IF / ELSIF`
- **D1–D3:** `CASE` expressions and statements
- **E1–E3:** Loops (`LOOP`, `WHILE` with a cursor, and `FOR`)
- **F1:** Combined employee profile report
- **G1:** The E2 figures in one SQL query

## My Approach

I started with the SQL tasks to revise joins and grouping, then completed the PL/SQL tasks in the order of the lesson, adding one new idea at a time.

In most blocks, I first retrieved the data using `SELECT INTO`, then calculated what was needed, such as age, years of service, and totals. After that, I used `IF` or `CASE` to make decisions and finally printed the results.

I also added short comments to each clause to make the code easy to follow.

## Challenges
In A1 I first joined on department ID, then saw that EMPLOYEES and COURSES store the department name, so I changed the join to match on the name.

In F1 I had  a CASE with no ELSE, so a high salary left the pay grade empty. I fixed it by adding ELSE 5.

## Lessons Learned

I learned that CASE has two endings. A CASE expression ends with END, a CASE statement ends with END CASE;

I also learned that inside a block i read values through the variable e.g v_emp.salary and i use %TYPE and %ROWTYPE instead of guessing the types.

lastly, I learned that in IF/ELSIF or CASE matters where the first true condition wins so I from the highest value down to avoid gaps.

## A1 Explanation: Why Joining Both Tables Gives Wrong Counts

When I joined the EMPLOYEES and COURSES tables to DEPARTMENTS at once, each employee row was repeated for every course in the same department. For Computer Science, 150 rows were returned, so COUNT gave 150 instead of 15 employees and 10 courses, and SUM(salary) added each salary 10 times. To avoid this, I used a correlated subquery, which counts the courses in a separate query for each department, so the employee rows cannot multiply the course count.

## How I tested 

To test my work, I forced other branches in B1, C1, C2 and D3 by changing the values to see each branch, not the one my data reaches.
I also compared E2,G1 and A1(a) since all three give the same results for confirmation, they agreed with each other.
I checked also the outputs against the task layout for example in F1 the employee 5 came back as Emma Coordinator instead of Tom Engineer, and in B3 the sample was Amy but I got George all these were checked and confirmed to be true to my data.

## How to Run

1. Connect to the Oracle schema containing the following tables:
   - `DEPARTMENTS`
   - `EMPLOYEES`
   - `COURSES`
   - `STUDENTS`
   - `ENROLLMENTS`

2. Open the SQL file:
   `20251SEN068_clauvine_chrissie_irakoze_kayitesi_assignment2.sql`

3. Run each task separately.

4. Make sure each PL/SQL block is executed with `/` after the `END;` statement.
