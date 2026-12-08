/* Task 25: 25_test_sales_alert.sql
   I run the check for April 2011, where sales were low, and for
   November 2011, where they were high. Then I try December 2010,
   which has no prediction, and a customer, who must be stopped by
   rule R2. Last I print the newest alerts. */

SET SERVEROUTPUT ON
BEGIN
  pkg_sales_alerts.check_month(4, DATE '2011-04-01');
  pkg_sales_alerts.check_month(4, DATE '2011-11-01');
  BEGIN pkg_sales_alerts.check_month(4, DATE '2010-12-01');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
  BEGIN pkg_sales_alerts.check_month(5, DATE '2011-04-01');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
END;
/

SELECT alert_type, message FROM alerts ORDER BY alert_id DESC FETCH FIRST 3 ROWS ONLY;