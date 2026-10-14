SET SERVEROUTPUT ON;

/*
===========================================
TASK A1: Students with Average Score of 85 or Above
Student: Mugisha Adore Christian | ID: 28859
===========================================
SELECT shows the output columns.
|| combines first_name and last_name into one name.
COUNT(e.score) counts only non-null scores.
ROUND(AVG(e.score), 1) limits the average to one decimal place.
MAX(e.score) gets the highest score for each student.
RANK() OVER (ORDER BY AVG(e.score) DESC) ranks students by average score.
JOIN links students to enrollments using student_id.
WHERE e.score IS NOT NULL removes missing marks before calculation.
GROUP BY groups the rows by student.
HAVING AVG(e.score) >= 85 keeps only students above the required average.
ORDER BY score_rank arranges the final result from strongest to weakest.
*/
SELECT s.first_name || ' ' || s.last_name AS full_name,
COUNT(e.score) AS graded_courses,
ROUND(AVG(e.score), 1) AS average_score,
MAX(e.score) AS highest_score,
RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY score_rank;

/*
===========================================
TASK A2: Course Fill Rate Using a Numeric FOR Loop
Student: Mugisha Adore Christian | ID: 28859
===========================================
FOR i IN 101..115 loops through the required course ID range.
SELECT ... INTO stores the course details in variables.
COUNT(*) counts the number of students already enrolled.
IF checks for zero or missing capacity before dividing.
NVL(v_max_students, 0) avoids division by zero.
ROUND(...) keeps the fill rate to one decimal place.
CASE assigns the demand label: Low, Moderate, or High.
IF / ELSIF / ELSE updates the category counters.
DBMS_OUTPUT.PUT_LINE prints the final course result.
|| joins the text and variable values into one output line.
*/

DECLARE
v_course_code courses.course_code%TYPE;
v_credits courses.credits%TYPE;
v_max_students courses.max_students%TYPE;
v_enrolled NUMBER;
v_fill_rate NUMBER;
v_label VARCHAR2(30);
v_low_count NUMBER := 0;
v_moderate_count NUMBER := 0;
v_high_count NUMBER := 0;
BEGIN
FOR i IN 101..115 LOOP
    SELECT course_code, credits, max_students
    INTO v_course_code, v_credits, v_max_students
    FROM courses
    WHERE course_id = i;

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = i;

    IF NVL(v_max_students, 0) = 0 THEN
        v_fill_rate := 0;
    ELSE
        v_fill_rate := ROUND(v_enrolled / v_max_students * 100, 1);
    END IF;

    v_label := CASE
                    WHEN v_fill_rate < 20 THEN 'Low Demand'
                    WHEN v_fill_rate < 50 THEN 'Moderate Demand'
                    ELSE 'High Demand'
                END;

    IF v_label = 'Low Demand' THEN
        v_low_count := v_low_count + 1;
    ELSIF v_label = 'Moderate Demand' THEN
        v_moderate_count := v_moderate_count + 1;
    ELSE
        v_high_count := v_high_count + 1;
    END IF;

    DBMS_OUTPUT.PUT_LINE(v_course_code || ' | Credits: ' || v_credits ||
                            ' | Enrolled: ' || v_enrolled || ' | Fill rate: ' ||
                            TO_CHAR(v_fill_rate, '990.0') || '% | ' || v_label);
END LOOP;
DBMS_OUTPUT.PUT_LINE('Low Demand courses: ' || v_low_count);
DBMS_OUTPUT.PUT_LINE('Moderate Demand courses: ' || v_moderate_count);
DBMS_OUTPUT.PUT_LINE('High Demand courses: ' || v_high_count);
END;
/