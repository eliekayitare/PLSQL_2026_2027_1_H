
SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC pkg_app.show_menu;
-- Officer
EXEC pkg_app.my_open_requests('officer_streets', 5);
EXEC pkg_app.submit_request('officer_streets','Rubbish/Recyclable Material Collection','Streets Department','500 Demo St','19130','Interface demo');
DEFINE new_id = 90000020
EXEC pkg_app.close_request('officer_streets', &new_id, 'Collected and cleared');
EXEC pkg_app.late_alerts('officer_streets', 5);
-- Analyst
EXEC pkg_app.agency_summary('analyst1', 5);
EXEC pkg_app.monthly_trend('analyst1');
EXEC pkg_app.estimate('analyst1','Abandoned Vehicle','Police Department');
-- Admin
EXEC pkg_app.list_users('admin1');
EXEC pkg_app.recent_history('admin1', 8);
-- Rules shown clearly
EXEC pkg_app.submit_request('analyst1','Graffiti Removal','Streets Department','1 Demo St','19130','x test');
EXEC pkg_app.submit_request('officer_inactive','Graffiti Removal','Streets Department','1 Demo St','19130','x test');
EXEC pkg_app.list_users('officer_streets');






