UMUHOZA KAYITARE KETTIA 
28754
PL/SQL ASSIGNMENT 4 README

Firstly there are some questions that were strictly to be answered in the readme so I had to begin with them which are:
Why does fn_can_enroll return VARCHAR2 instead of BOOLEAN?
The functions needs to return not just true or false but also other datatypes adding on that the SQL does n’t support returning functions.
What would happen if we used a BOOLEAN function in a SELECT?
SQL can not handle a Boolean value in the resulst that is why we use varchar so we would get an error such as ORA-06553 (PLS-382: expression is of wrong type)
Phase 3 compared with the Phase 0 GPA check.
In Phase 0 we performed a baseline GPA check to compare each student's stored GPA with the GPA calculated from their graded courses using Rule R7 where as for the Phase 3 results with the Phase 0 baseline to see whether the procedure corrected the differences since we had to keep the records accurate nkuko muri rules it is in.

PHASE O: What I did, What I learnt and what was hard or a challenge?
We went back to plain SQL and created tables REGISTRAR_LOG and REGISTRAR_LOG_SEQ,  since this part wasn’t that confusing I had no challenge.
PHASE 1: What I did, What I learnt and what was hard or a challenge?
Created the 5 functions using CREATE OR REPLACE FUNCTION what I learnt was that one could call all the functions at once as you had said one had to do in the assignment also here I did enecounter a challenge since functions aren’t confusing as procedures or packages
PHASE 2: What I did, What I learnt and what was hard or a challenge?
Here we had the procedures that perfomed the thing but with help of the functions.
PHASE 3: What I did, What I learnt and what was hard or a challenge?
pr_recalculate_all_gpas processes every Active student with enough graded courses and counts the changes. pr_course_report prints each course with seats left, graded count, average and the grade distribution, then a department total  so here what was hard is the if the department was null everything else had to be null as the rules go and the lesson was that for the data to be exact I had to rollback and where I didn’t when I got to phase 4 I had to go back and do it in order to have matching data .
PHASE 4: What I did, What I learnt and what was hard or a challenge?

Here it was more of challenges but we used one block to check all the things we did ij past phases meaning an error here had to take me back to the past phases and also the tables were back to their state after the rollback.
