-- Nkurunziza Umberto Andy | Student ID: 29815
-- TASK 2 | SECTION F: BONUS

-- ===========================================
-- TASK F1: Rank students within enrollment-date cohorts
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Use RANK over each distinct enrollment_date cohort, highest GPA first.
-- Expected output: Columns: STUDENT_NAME, ENROLLMENT_DATE, GPA, COHORT_RANK. Tied GPAs share a rank.

-- Purpose: RANK partitions students by enrollment date and sorts each cohort by GPA.
-- ===========================================
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date, gpa,
       RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students
ORDER BY enrollment_date, cohort_rank;
