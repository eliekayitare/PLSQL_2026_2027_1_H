# Assignment 3 - PL/SQL Blocks and Cursors

Kayitesi Irakoze Chrissie Clauvine (20251SEN068)
Ikirezi Ange Monia (20251SEN323)

Course: Database Development with PL/SQL (INSY 8311)

Files: `assignment3.sql`, `README.md` and the PDF report

## About this project

`assignment3.sql` has one query or PL/SQL block for every task from A1 to G1. All of them work on the university tables we were given: students, courses, enrollments, employees and departments. The script only reads and updates data that is already there, so it does not create any tables.

Here is what each task does, in short:

- A1: ranks students whose average score is 85 or higher.
- A2: goes through courses 101 to 115, works out how full each one is and labels it Low, Moderate or High Demand.
- B1: marks the graded Mathematics enrollments as Completed, prints how many rows changed, then rolls back.
- B2: deletes one enrollment, checks whether anything was found, then rolls back.
- C1: lists the students who enrolled on 2024-09-01 with their GPA, the total and the average GPA.
- C2: fetches the top 5 salaries and prints the cursor state (open or closed) and the row count along the way.
- D1: prints the class list of courses 101, 103 and 110 using a cursor with a parameter.
- D2: for each department, lists the employees paid above that department's average.
- E1: uses a `SYS_REFCURSOR` that opens a different query depending on the report type.
- F1: adds 3 points to scores under 80 in course 101 using `FOR UPDATE` and `WHERE CURRENT OF`, then rolls back.
- G1: a full report for each Computer Science course, with min, max, average, a label and the students below average.

## What you need

- An Oracle database with the university tables already loaded
- Oracle SQL Developer (this is what we used for all the screenshots)

The columns we used are:

- students: student_id, first_name, last_name, email, gpa, enrollment_date
- courses: course_id, course_code, course_name, credits, department, instructor, max_students
- enrollments: student_id, course_id, score, grade, status
- employees: first_name, last_name, department, salary
- departments: department_name

## How to run the .sql file

1. Save `assignment3.sql` somewhere easy to find on your computer.
2. Open SQL Developer and connect to the database using the user that owns the university tables.
3. Check that the tables are visible by running this:
   ```sql
   SELECT COUNT(*) FROM students;
   SELECT COUNT(*) FROM enrollments;
   ```
   If you get `ORA-00942: table or view does not exist`, you are probably connected as the wrong user, or the data was never loaded.
4. Go to File > Open and pick `assignment3.sql`.
5. To run everything at once, click "Run Script" (or press F5). The results show up in the Script Output tab. If you would rather test one task at a time, highlight that task, from its first line down to the `/` at the end, and press F5.
6. Every PL/SQL block starts with `SET SERVEROUTPUT ON;`. Without it nothing gets printed. If the output tab is still empty, open View > Dbms Output, click the green plus sign and choose your connection.
7. Task A1 is a normal SELECT, so its table appears in the Query Result tab. Use Ctrl+Enter to run just that query.
8. Compare what you get with the screenshots in the PDF report.

## How we tested it

We ran each task on its own and checked the output before moving on to the next one.

B1, B2 and F1 change data, but each of them ends with a ROLLBACK, so nothing is saved and you can run them again as many times as you like. In B1, 8 enrollments were marked as Completed and then rolled back. In F1, three students in course 101 were curved (students 1008, 1040 and 1046), for example 78.5 (B) became 81.5 (B), and then everything was rolled back.

For E1, the variable `v_report` is set to `'HONOURS'` in the script. To see the other reports, change it to `'PROBATION'` or `'NEW_INTAKE'` and run the block again. Any other word prints "Unknown report type".

For B2 we used student 1050 and course 105. If you want to see the "no enrollment found" message, change one of those numbers to something that doesn't exist.

In A2, 11 courses came out as Low Demand, 4 as Moderate and none as High. In G1, 10 Computer Science courses were processed, CS501 had the highest average (93.8) and 26 students were below their course average in total.

The cursor blocks also have an exception section. If something goes wrong it closes the cursor and prints a line that starts with "Error:".

## Problems you might run into

- Nothing is printed: `SERVEROUTPUT` is off. Run `SET SERVEROUTPUT ON;` or open the Dbms Output panel.
- `ORA-00942`: you are connected to the wrong user, or the tables are not loaded.
- `ORA-01403: no data found`: one of the course IDs used in a loop is missing from the courses table. A2 expects 101 to 115 to exist.
- A block seems to hang or never finishes: the `/` after `END;` is missing. It has to be on a line of its own.
- Your numbers are different from ours: your data is probably different. The logic is the same, so just compare with your own output.
