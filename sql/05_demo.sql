-- Demo script. Highlight ONE block at a time, then click Run Script.
-- Run as QUAKE.

-- BLOCK 1: design
SET SERVEROUTPUT ON SIZE UNLIMITED
SELECT table_name FROM user_tables ORDER BY table_name;

-- BLOCK 2: data cleaning
SELECT rows_read, rows_loaded, rows_rejected FROM data_imports WHERE rows_read > 1;
SELECT reason, COUNT(*) AS total FROM rejected_rows GROUP BY reason;

-- BLOCK 3: a role is blocked (the error is expected)
BEGIN
    pkg_alerts.close_alert('PUBLIC1', 1);
END;
/

-- BLOCK 4: an automatic alert from a trigger
BEGIN
    pkg_admin.add_event('ADMIN1', 'demo-001', -1.95, 30.06, 10, 7.2, 'Rwanda');
END;
/
SELECT e.event_id, e.magnitude, e.place, a.status
  FROM alerts a
  JOIN earthquakes e ON e.quake_id = a.quake_id
 WHERE e.event_id = 'demo-001';

-- BLOCK 5: history, then remove the demo event
BEGIN
    pkg_reports.show_history('ADMIN1');
END;
/
ROLLBACK;

-- BLOCK 6: answers and charts
BEGIN
    pkg_reports.top_regions('PUBLIC1');
    pkg_reports.yearly_trend('PUBLIC1');
END;
/

-- BLOCK 7: prediction
BEGIN
    pkg_forecast.run_forecast('OFFICER1');
END;
/
