- How the Triggers Work Together

- The triggers are organised so that each trigger is responsible for a specific business rule or database action.

- The validation triggers protect the data before invalid values can be stored. They validate the relevant values for students, courses, enrollments, and scores.

- The audit triggers record important INSERT, UPDATE, and DELETE activity in the audit table.

- The cascade trigger handles the relationship between student status and enrollments. When a student changes from Active to Suspended, the student's existing Active enrollments are changed to Dropped as required by the assignment.

- The support package contains reusable logic used by the triggers. Keeping this logic in a package avoids repeating the same calculations and rules in multiple trigger bodies.

- Order in Which Triggers Fire for an INSERT on ENROLLMENTS

For an INSERT on ENROLLMENTS, the trigger processing follows the applicable timing points:
1. BEFORE STATEMENT logic runs first, where applicable, to prepare statement-level information.
2. The BEFORE EACH ROW validation trigger runs for the new enrollment and checks the values that can be validated for the individual row.
3. AFTER EACH ROW logic runs where applicable for the inserted row.
4. AFTER STATEMENT logic runs after all rows affected by the INSERT have been processed. Statement-level checks that require the complete ENROLLMENTS table state are performed here.
5. The audit trigger records the INSERT operation in the audit information required by the assignment.

- This ordering is important because a row-level trigger should not directly query the mutating ENROLLMENTS table. Statement-level processing is used for rules that need to examine the set of enrollment rows after the statement has been processed.

- Design Decisions

. The triggers were separated according to responsibility rather than putting all business rules into one trigger.

. Validation was kept separate from auditing so that rejecting invalid data and recording database activity are handled independently.

. Reusable calculations and business rules were placed in the support package instead of being duplicated in several triggers.

. Statement-level processing was used for enrollment rules that require checking other rows in ENROLLMENTS. This avoids the mutating-table problem associated with querying ENROLLMENTS directly from a row-level trigger.

. The audit functionality was implemented separately so that changes to the main tables can be tracked without mixing audit code into every validation rule.

. The cascade behaviour was implemented as a separate trigger because changing a student's status and updating the student's enrollments are related actions with their own business rule.

- Lessons Learned

- I learned that database triggers can automatically enforce business rules when INSERT, UPDATE, or DELETE operations occur.

- I learned the difference between row-level and statement-level triggers. Row-level triggers process individual rows, while statement-level triggers process the statement as a whole.

- I learned why the mutating-table problem occurs when a row-level trigger tries to query the table currently being modified. Rules that need information from other rows of the same table should therefore be handled using appropriate statement-level processing.

- I learned that trigger timing matters. BEFORE triggers are useful for validation before data is stored, while AFTER triggers are useful when an action should occur after the relevant database operation.

- I also learned that putting reusable logic into a package reduces duplication and makes trigger code easier to maintain.

- Challenges Faced:

- One challenge was deciding which rules belonged in row-level triggers and which rules required statement-level processing.

- Another challenge was handling enrollment rules that depend on other rows in ENROLLMENTS without causing a mutating-table error.

- Another challenge was coordinating validation, auditing, and cascade behaviour so that the triggers work together without producing conflicting results.

- Testing the triggers was also challenging because an incorrect trigger timing or condition can cause an operation to fail even when the SQL statement itself is valid.

- The integration testing required careful control of the test data and transaction so that the required changes could be tested and then rolled back without permanently changing the supplied database data.

- Phase 3 Questions

- Phase 3 Question 1
The validation triggers are separated from the audit triggers because they have different responsibilities. Validation triggers determine whether an operation is allowed, while audit triggers record database activity. Keeping them separate makes the design easier to understand, test, and maintain.

- Phase 3 Question 2
The mutating-table problem occurs when a row-level trigger attempts to query or modify the table that is currently being changed. The table is in the middle of the DML operation and therefore cannot safely be queried in that way from the row-level trigger. Enrollment rules that require information from other enrollment rows are therefore handled using statement-level processing.

- Phase 3 Question 3
A BEFORE trigger is appropriate when the database needs to validate or prepare values before the row is stored. An AFTER trigger is appropriate when the required action should occur after the DML operation has successfully affected the row. For example, validation can be performed before the operation, while audit recording can be performed after the operation.


- Phase 5 Questions

- Phase 5 Question 1
The triggers and support package were designed to work together by separating reusable logic, validation, auditing, and cascade behaviour. The support package provides common logic, validation triggers protect the data, audit triggers record changes, and the cascade trigger maintains the required relationship between student status and enrollments.

- Phase 5 Question 2
The trigger design makes the database more reliable because the business rules are enforced at the database level. This means the rules still apply when data is changed through a different SQL statement or application.

- Phase 5 Question 3
The most important lesson from the integration testing was that trigger behaviour must be tested as a complete system rather than as isolated pieces. A trigger can be correct by itself but still cause an unexpected result when it interacts with another trigger, package, or DML operation.