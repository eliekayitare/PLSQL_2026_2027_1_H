

- students names and ID: ITURINDE Ange (20251SEN077)
 -                       Thierry MPIRIWENIMANA (20251SEN152)

# Assignment 3: How We Wrote the SQL

We used Oracle and PL/SQL. The tables are `students`, `enrollments`, `courses`, `employees` and `departments`.

---

## Start here

Do these three things before any task:

1. Type `SET SERVEROUTPUT ON` at the top. Without it, your printed messages will not show and you will think your code did nothing.
2. Run `DESC` on each table (for example `DESC students;`). We lost time at the start because we guessed column names. Look first, then write.
3. Remember that every PL/SQL block ends with `END;` and then a `/` on its own line. The `/` is what makes Oracle run the block.

A few words that come up a lot:

| Word | What it means for us |
|------|----------------------|
| `%TYPE` | Take the same data type as that column |
| `%ROWTYPE` | Take the same shape as a whole row |
| Cursor | Something that reads the rows of a query one at a time |
| `ROLLBACK` | Undo the change, so the data stays as it was |
| `COMMIT` | Keep the change for good |
| `PUT_LINE` | Print one line of text |

---

## Task A1: Top students with RANK()

We want students with an average score of 85 or more, and we want them ranked.

1. Join `students` and `enrollments` on `student_id`.
2. Put the first and last name together with `||` to make `full_name`.
3. Add `WHERE score IS NOT NULL`, so courses without a score do not count.
4. `GROUP BY` the student. We need one row for each student.
5. Add `COUNT`, `AVG` (rounded to 1 decimal) and `MAX` for the score.
6. Add `RANK() OVER (ORDER BY AVG(e.score) DESC)` for the rank.
7. Use `HAVING AVG(e.score) >= 85`. We first tried `WHERE` here and it failed, because `WHERE` cannot filter an average. `HAVING` can.
8. Sort by rank, then by name.

Only round the number you show on screen. Filter and rank with the real number, or students near 85 can end up in the wrong place.

---

## Task A2: A FOR loop with SELECT INTO

We check courses 101 to 115 and give each one a demand label.

1. In `DECLARE`, make variables with `%TYPE` for the course code, credits and max students.
2. Add number variables for the enrolled count and the fill rate. Add three counters (low, moderate, high) that start at `0`.
3. Write `FOR i IN 101..115 LOOP`.
4. Use `SELECT ... INTO` to get the course details for `course_id = i`.
5. Use a second `SELECT COUNT(*) INTO` to count the enrolled students.
6. Fill rate = enrolled divided by max, times 100.
7. Use `CASE` for the label. Under 20 is Low Demand, under 50 is Moderate Demand, anything else is High Demand.
8. Use `IF / ELSIF / ELSE` to add 1 to the right counter.
9. Print one line per course. Round the fill rate only inside the print line.
10. After the loop, print the three totals.

---

## Task B1: Implicit cursor

We mark graded Mathematics enrollments as "Completed" and print how many rows changed.

1. Write one `UPDATE enrollments SET status = 'Completed'`.
2. Keep only rows with a score.
3. Get the Mathematics course ids with a subquery, like `course_id IN (SELECT course_id FROM courses WHERE department = 'Mathematics')`. This way we do not type ids by hand.
4. Check `SQL%FOUND` straight after the `UPDATE`. If it is true, print `SQL%ROWCOUNT`. If not, print "No enrollments updated".
5. Finish with `ROLLBACK`.

Check right after the `UPDATE`. Any later statement will reset these values.

---

## Task B2: SQL%NOTFOUND

We try to delete one enrollment and print a message that matches what happened. We do it twice.

**Part 1: course 999.** This course does not exist.

1. Make two `%TYPE` variables: student `1050` and course `999`.
2. Write one `DELETE` using those two variables.
3. If `SQL%NOTFOUND` is true, print "No enrollments found...". Otherwise print "Enrollment removed".
4. `ROLLBACK`.

**Part 2: course 105.** Student 1050 is enrolled here.

1. Copy the same block.
2. Change the course to `105`.
3. This time one row is deleted, so you get "Enrollment removed". Then `ROLLBACK`.

`SQL%ISOPEN` is always `FALSE` for implicit cursors. Oracle closes them for you.

---

## Task C1: Explicit cursor

We list the students who joined on 2024-09-01, with the best GPA first.

1. Write the cursor in `DECLARE`. Select id, full name, email and GPA. Filter on `enrollment_date = DATE '2024-09-01'`. Order by `gpa DESC, student_id`.
2. Make a record: `v_rec c_student%ROWTYPE;`
3. Make a counter and a GPA total, both starting at `0`.
4. In `BEGIN`: `OPEN`, start a `LOOP`, `FETCH` into the record, then `EXIT WHEN c_student%NOTFOUND;`.
5. Inside the loop, add 1 to the counter, add the GPA to the total, and print the student.
6. After the loop, `CLOSE` the cursor.
7. Print the total. If the count is above 0, also print the average (total divided by count).
8. Add an `EXCEPTION` part. If anything fails, close the cursor if it is still open, then use `RAISE;`.

---

## Task C2: Cursor attributes

We print the top 5 salaries and show when the cursor is open or closed.

1. Write a cursor on `employees`, ordered by `salary DESC, employee_id`.
2. Inside `DECLARE`, write a small procedure `show_state`. It prints OPEN or CLOSED by checking `%ISOPEN`.
3. Call `show_state` before `OPEN`, after `OPEN`, and after `CLOSE`.
4. In the loop, `FETCH`, then `EXIT WHEN %NOTFOUND`. Print `%ROWCOUNT` as the line number.
5. Add `EXIT WHEN c_emp%ROWCOUNT = 5;` to stop after five rows.
6. After the loop, print `%ROWCOUNT`. It says 5, not the full total, because we stopped early.

---

## Task D1: Cursor with a parameter

We print a class list for courses 101, 103 and 110.

1. Write a cursor that takes a parameter, `c_roster(p_course_id ...)`. Join `enrollments` and `students`.
2. Use `ORDER BY e.score DESC NULLS LAST`, so students without a score go to the bottom.
3. Write a small procedure, `print_roster(p_id)`.
4. In it, get the course name with `SELECT ... INTO`.
5. Use `FOR r IN c_roster(p_id) LOOP`. A cursor FOR loop opens and closes the cursor for you, which is nice.
6. In the loop, add 1 to the total. If the score is not null, add 1 to the graded count and add the score to the sum. Print each student, and show "Not graded" when the score is null.
7. After the loop, if the total is 0 print "No students enrolled". Otherwise print the totals and the average (sum divided by graded).
8. In `BEGIN`, call the procedure for 101, 103 and 110.

---

## Task D2: Nested cursors

For each department, we list the staff who earn more than the department average.

1. Write an outer cursor `c_dept` for the department names.
2. Write an inner cursor `c_above` with two parameters: the department and a minimum salary.
3. Use `FOR d IN c_dept LOOP`.
4. For each department, use `SELECT COUNT(*), AVG(salary) INTO ...`.
5. If the count is 0, print "No staff in this department".
6. If not, print the average. Then use `FOR e IN c_above(d.department_name, v_avg) LOOP` to print each person and how far above average they are.
7. Keep one counter for the department and one running total for everything.
8. If nobody was listed, print "No employee earns above the average".
9. At the end, print the running total.

---

## Task E1: Cursor variable

We use one cursor variable to run three different reports.

1. Make `v_cur SYS_REFCURSOR;` and variables for the four columns (id, name, GPA, date).
2. Use an outer `FOR i IN 1..4` loop. With `CASE`, turn each number into a report name: HONOURS, PROBATION, NEW_INTAKE and BAD_TYPE. The last one is there on purpose, to test the error message.
3. Use `IF / ELSIF / ELSE` to open the cursor for a different query each time:
   - HONOURS: `gpa >= 3.7`
   - PROBATION: `gpa < 3.0`
   - NEW_INTAKE: `enrollment_date >= DATE '2024-09-01'`
   - anything else: print "Unknown report type" and do not open the cursor
4. Keep the same four columns in the same order in all three queries. That is the only reason one loop can print all of them.
5. Check `IF v_cur%ISOPEN`. Then `FETCH` in a loop, `EXIT WHEN %NOTFOUND`, print each row, print `%ROWCOUNT`, and `CLOSE`.
6. Add an `EXCEPTION` part that closes the cursor and uses `RAISE;`.

---

## Task F1: FOR UPDATE and WHERE CURRENT OF

We add 3 points to low scores in course 101.

1. Write a cursor for course 101, graded rows only, with scores below 80.
2. End the query with `FOR UPDATE OF score, grade`. This locks those rows so nobody else can change them while we work.
3. Use `FOR r IN c_curve LOOP`.
4. In the loop, the new score is `LEAST(r.score + 3, 100)`, so it never goes over 100.
5. Use `CASE` for the new grade: 90 and up is A, 80 is B, 70 is C, 60 is D, below that is F.
6. Run `UPDATE enrollments SET score = ..., grade = ... WHERE CURRENT OF c_curve;`. It changes only the row the cursor is on.
7. Print the old and new score and grade for each student.
8. After the loop, print how many rows we changed, then `ROLLBACK`.

---

## Task G1: Computer Science course report

This is the biggest task. We build a full report for each Computer Science course, and we do not use `AVG()` or `COUNT()` queries.

1. Write the outer cursor `c_courses` for Computer Science courses, ordered by course code.
2. Write a second cursor, `c_enr(p_course_id)`, with a parameter. It joins students and enrollments.
3. `OPEN c_courses`, then `LOOP`, `FETCH`, and `EXIT WHEN %NOTFOUND`.
4. At the start of each course, reset all the variables (counts, sum, min, max, names).
5. **Pass 1:** Loop through `c_enr(...)`. Count the enrolled students. For graded students, add to the sum and keep track of the smallest and largest score.
6. Work out the average (sum divided by graded). If nobody has a grade, leave it empty.
7. Use `CASE` for the label. No grades is "No results yet", 85 and up is "Strong", 75 and up is "Satisfactory", and the rest is "Needs Attention".
8. **Pass 2:** Loop through `c_enr(...)` a second time. Now we know the average, so we can collect the names of students below it.
9. Print the report for the course: name, instructor, enrolled, graded, min, max, average, label and the below-average names.
10. Keep the best average and a running total of below-average students.
11. `CLOSE c_courses` and print the summary.
12. Add an `EXCEPTION` part that closes the cursor and uses `RAISE;`.




