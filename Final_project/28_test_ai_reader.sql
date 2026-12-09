/* Task 28: 28_test_ai_reader.sql
   I test the AI user. It must be able to read my views, but it must
   not be able to read my real tables or change anything. */

SELECT COUNT(*) AS months FROM retail.v_ai_monthly_sales;
SELECT COUNT(*) AS forecast_rows FROM retail.v_ai_forecast;
SELECT table_name, privilege FROM user_tab_privs ORDER BY table_name;

SET SERVEROUTPUT ON
BEGIN
  BEGIN
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM retail.invoices';
    DBMS_OUTPUT.PUT_LINE('Read of invoices NOT blocked (problem)');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Read invoices: ' || SQLERRM); END;

  BEGIN
    EXECUTE IMMEDIATE 'DELETE FROM retail.v_ai_alerts';
    DBMS_OUTPUT.PUT_LINE('Delete NOT blocked (problem)');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Delete alerts: ' || SQLERRM); END;
END;
/