Names: Bisage Annah Melissa
Id: 29800
Assignment 5

#1.Package dependencies

# setup and baseline package is the base it doesn't depend on none other and acts as the base layer.

# reg_util_pkg depends on reg_constants_pkg, for the grade boundaries, the rounding step and the Active status.

# registrar_pkg depends on reg_constants_pkg and reg_util_pkg. It uses the constants for the rules and log action names, and reg_util_pkg for seats_left, student_name, round_score and letter_grade.

# report_pkg depends on reg_constants_pkg and reg_util_pkg. It uses the tuition rate, the Active status, letter_grade, seats_left, student_name and format_rwf.



#2.QUESTIONS ASKED ON EACH PHASE

# Phase 1 

It has no body because it has only constants declarations that are specified and there is nothing to implement thus no need of a body. Dependent packages which are reg_util_pkg , registrar_pkg and report_pkg are termed as INVALID when specifications are changed and must be recompiled.

# Phase 3
Initialization runs once per session , In the second call the output is the same as the one in the first call and for a new session it will be fetched in the memory.


# Phase 5
Counters were not changed because Rollback can't do that it only reverses changes to data in the tables.

# Phase 5

It does not force callers to recompile because no changes were made to the specifications and doesn't refer to the body that holds the codes and their implementation


#Lessons

Counters describe what sessions did not what they stored.

What package body holds and what could possibly alter and affect it.

Reuse of already compiled functions and procedures.

How dependency works and effect they have on each other.


#Challenges

Distinguishing invalidation and recompiling.

Determining the effect of Rollback and where it can make change.

Schema errors through assumptions.



