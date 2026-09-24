-For any user to be able to run my SQL queries, they should ensure the following:

1. REQUIREMENTS

Before running the project, make sure you have:

-Oracle Database installed and running
-Oracle SQL Developer installed
-The required SQL files:

  -dataset.sql – creates the tables and inserts the data
  -29009-uwase-helene-assignment1.sql – contains the assignment queries

2. How to Run

-Open Oracle SQL Developer

Open Oracle SQL Developer and connect to the Oracle database using your Oracle username and password.(USER: LECTURER AND PASSOWRD: AUCA2025)

-Load the Dataset

-Open the dataset.sql in SQL Developer.

-Run the entire script using F5

-This creates the required tables and inserts the sample data.

3. Check the data

You can also check the data with:

SELECT * FROM employees;

4. Run the Assignment Queries

Open assignment1.sql, and run the queries. The results will appear in the 'Query Result' section of SQL Developer.

-Important:

-You should Run dataset.sql before running assignment1.sql.
-Use the same Oracle database connection for both files.
-Make sure the table and column names match those in the dataset.
-Check that every query executes without errors.
-Each query should include a comment explaining the SQL technique used.

-Troubleshooting:

_ORA-00942: table or view does not exist. You should make sure the dataset has been executed and that you are connected to the correct Oracle user.

_ORA-00904: invalid identifier: Check that the column name used in the query matches the column name in the table.

-Quick Execution Order (IN BRIEF/SUMMARY)

1. Open Oracle SQL Developer
2. Connect to Oracle Database
3. Open dataset.sql
4. Run dataset.sql (F5)
5. Verify the tables/data
6. Open assignment.sql
7. Run the queries
8. Check the results
