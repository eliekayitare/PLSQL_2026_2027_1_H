#BISAGE ANNAH MELISSA
#ID 29800
# ASSIGNMENT 4


#This assignment consist of 5 phases namely: 
#01_setup_and_baseline
#02_functions
#03_procedures
#04_batch_and_report
#05_registration_day_test

#01_setup_and_baseline phase

This phase created the log table registrar_log and its sequence. It runs three read-only baseline queries which are course capacity, GPA check and students waiting for grades.

#02_functions

This phase was to create five helper functions namely :fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average and fn_can_enroll.


#03_procedures
This phase served to create the five core procedures: pr_log_action, pr_round_score, pr_enroll_student, pr_record_score and pr_recalculate_gpa. It also tests the rounding.


#04_batch_and_report

This phase served to create pr_recalculate_all_gpas and pr_course_report . Used to test both, with rollbacks after the GPA test


#05_registration_day_test

This phase tests conditions, seven enrollment requests, four score requests, two GPA recalculations and a report. It verifies the log and the objects, then ends with ROLLBACK.



#Which rules each phase applies

#R1–R4 (who may enroll) are in fn_can_enroll, and pr_enroll_student applies them.
#R5 (scores 0 to 100, rounded to 0.5) is in pr_round_score and pr_record_score.
#R6 (letter grades) is in fn_letter_grade.
#R7 (GPA) is in pr_recalculate_gpa and the batch procedure.
#R8 (logging with user and time) is in pr_log_action.
#R9 (no COMMIT or ROLLBACK inside the objects) holds everywhere, and the test scripts roll back instead.

#Lessons

# Understood the difference between procedures and function and their similarities.
# Learned why a proper foundation is important through the first phase implementation.
# Importance of testing and challenging rules.
# How batches simplify work and reduce repetition.

# Challenges

# ROLLBACK not restoring everything.
# Procedures compiling without warning.
# Syntax errors.
# File path errors while running scripts.




