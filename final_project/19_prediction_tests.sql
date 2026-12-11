SET SERVEROUTPUT ON
-- P1. Only an admin may rebuild predictions (expect ORA-20002)
BEGIN pkg_predict.build_predictions(pkg_access.user_id_of('officer_streets')); END;
/
-- P2. Admin rebuilds: compares methods, picks the winner, stores predictions
BEGIN pkg_predict.build_predictions(pkg_access.user_id_of('admin1')); END;
/
-- P3. What was stored
SELECT method, test_rows, mae_hours, rmse_hours, is_selected FROM prediction_eval ORDER BY method;
SELECT method, COUNT(*) predictions FROM predictions GROUP BY method;
-- P4. The prediction is used by the system (warns about a late target)
BEGIN pkg_predict.estimate_resolution(pkg_access.user_id_of('officer_streets'),
  'Rubbish/Recyclable Material Collection','Streets Department'); END;
/
BEGIN pkg_predict.estimate_resolution(pkg_access.user_id_of('officer_police'),
  'Abandoned Vehicle','Police Department'); END;
/
-- P5. An inactive user is stopped here too (expect ORA-20001)
BEGIN pkg_predict.estimate_resolution(pkg_access.user_id_of('officer_inactive'),
  'Abandoned Vehicle','Police Department'); END;
/