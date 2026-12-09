-- 10_demo.sql  -  RTS-IMDS live demo, in the same order as the demo video.
-- Run as RTS_IMDS. Select one STEP block and press F5 (Run Script).
-- Users: 1 admin_alice (ADMIN), 2 officer_jean (OFFICER), 3 officer_grace (OFFICER), 4 analyst_eric (ANALYST)
SET SERVEROUTPUT ON

VARIABLE seg NUMBER
VARIABLE acc NUMBER
VARIABLE veh NUMBER
VARIABLE veh2 NUMBER

-- =====================================================================
-- STEP 1 (slide)  Problem, users, data (12,316 rows, Kaggle Addis Ababa), 6 rules, 5 questions
-- STEP 2 (terminal)  git branch   /   git log --oneline --date=short --format="%ad %s" -15
-- STEP 3 (image)  docs/erd.png  - name one pk_, one fk_, one ck_ constraint out loud
-- =====================================================================

-- =====================================================================
-- STEP 4  Prove the tables and constraints exist
-- =====================================================================
SELECT table_name,
       COUNT(CASE WHEN constraint_type = 'P' THEN 1 END) pk,
       COUNT(CASE WHEN constraint_type = 'R' THEN 1 END) fk,
       COUNT(CASE WHEN constraint_type = 'U' THEN 1 END) uk,
       COUNT(CASE WHEN constraint_type = 'C' AND constraint_name NOT LIKE 'SYS%' THEN 1 END) chk
FROM user_constraints
WHERE table_name NOT LIKE 'STG%' AND table_name NOT LIKE 'LOAD%'
GROUP BY table_name ORDER BY table_name;

-- =====================================================================
-- STEP 5  Load the real data and show the load report (reload = clean start for the demo)
-- Say: each problem found and how it was handled (fixed, flagged, or rejected with a reason)
-- =====================================================================
EXEC pkg_admin.run_load(p_user_id => 1, p_reload => 'Y');

SELECT reason, line_no, SUBSTR(detail, 1, 60) detail
FROM load_rejects
WHERE run_id = (SELECT MAX(run_id) FROM load_runs) AND ROWNUM <= 3;

-- =====================================================================
-- STEP 6  Break a business rule on purpose, then do it right
-- =====================================================================
EXEC SELECT MIN(segment_id) INTO :seg FROM road_segments WHERE is_blackspot = 'Y';

-- R3: FATAL with 0 casualties  -> ORA-20011
EXEC pkg_officer.log_accident(p_user_id => 2, p_segment_id => :seg, p_time => '23:40', p_day => 'Saturday', p_severity => 'FATAL', p_casualties => 0);

-- R2: report dated next week  -> ORA-20010
EXEC pkg_officer.log_accident(p_user_id => 2, p_segment_id => :seg, p_time => '23:40', p_day => 'Saturday', p_severity => 'FATAL', p_casualties => 2, p_reported_at => SYSDATE + 7);

-- Correct  -> saved
EXEC pkg_officer.log_accident(p_user_id => 2, p_segment_id => :seg, p_time => '23:40', p_day => 'Saturday', p_severity => 'FATAL', p_casualties => 2, p_light => 'Darkness - no lighting', p_cause => 'Overspeed');

-- =====================================================================
-- STEP 7  Roles and inactive accounts are stopped (checked inside PL/SQL)
-- =====================================================================
-- Admin switches officer_grace off
EXEC pkg_admin.set_user_status(p_user_id => 1, p_target_user => 3, p_active => 'N');

-- Inactive officer  -> ORA-20001
EXEC pkg_officer.log_accident(p_user_id => 3, p_segment_id => :seg, p_time => '08:15', p_day => 'Monday', p_severity => 'SLIGHT', p_casualties => 1);

-- Analyst tries an officer action  -> ORA-20002
EXEC pkg_officer.log_accident(p_user_id => 4, p_segment_id => :seg, p_time => '08:15', p_day => 'Monday', p_severity => 'SLIGHT', p_casualties => 1);

-- Active officer  -> saved
EXEC pkg_officer.log_accident(p_user_id => 2, p_segment_id => :seg, p_time => '08:15', p_day => 'Monday', p_severity => 'SLIGHT', p_casualties => 1);

-- Switch grace back on
EXEC pkg_admin.set_user_status(p_user_id => 1, p_target_user => 3, p_active => 'Y');

-- =====================================================================
-- STEP 8  Triggers firing (automatic actions)
-- =====================================================================
-- 1. Fatal accident -> FATAL alert (trg_acc_alert) + segment total +1 (trg_segment_totals)
EXEC pkg_officer.log_accident(p_user_id => 2, p_segment_id => :seg, p_time => '22:10', p_day => 'Friday', p_severity => 'FATAL', p_casualties => 1, p_light => 'Darkness - no lighting', p_cause => 'Drunk driving');
EXEC :acc := pkg_officer.g_last_accident_id;
SELECT alert_type, message FROM accident_alerts WHERE accident_id = :acc;

-- 2. Unlicensed driver added -> automatic NO_LICENSE ticket, fine filled in (trg_license_ticket, trg_ticket_fine)
EXEC pkg_officer.add_vehicle_to_accident(p_user_id => 2, p_accident_id => :acc, p_vehicle_type => 'Automobile', p_experience => 'No Licence');
EXEC SELECT MAX(vehicle_id) INTO :veh FROM accident_vehicles WHERE accident_id = :acc;

-- 3. Two more critical tickets = 3 unpaid critical -> vehicle SUSPENDED (trg_repeat_offender, rule R5)
EXEC pkg_officer.issue_ticket(p_user_id => 2, p_accident_id => :acc, p_vehicle_id => :veh, p_violation_code => 'OVERSPEED');
EXEC pkg_officer.issue_ticket(p_user_id => 2, p_accident_id => :acc, p_vehicle_id => :veh, p_violation_code => 'DRUNK_DRIVING');

SELECT t.ticket_id, v.violation_code, t.fine_amount, t.status, ve.reg_status AS vehicle_status
FROM tickets t
JOIN violations v ON v.violation_id = t.violation_id
JOIN vehicles ve  ON ve.vehicle_id  = t.vehicle_id
WHERE t.vehicle_id = :veh ORDER BY t.ticket_id;

-- 4. Suspended vehicle can't join a new report  -> ORA-20013
EXEC pkg_officer.add_vehicle_to_accident(p_user_id => 2, p_accident_id => :acc - 1, p_vehicle_id => :veh);

-- All triggers and the event each one reacts to
SELECT trigger_name, triggering_event, table_name FROM user_triggers ORDER BY table_name, trigger_name;

-- =====================================================================
-- STEP 9  History: who did what, when (application user, not the DB user)
-- =====================================================================
EXEC pkg_admin.show_audit(p_user_id => 1, p_rows => 8);

-- =====================================================================
-- STEP 10  Answers (+ notebook charts and the 3 findings in notebook/analysis.ipynb)
-- =====================================================================
EXEC pkg_analyst.q1_blackspots(p_user_id => 4, p_top => 8);
EXEC pkg_analyst.q2_conditions(p_user_id => 4);

-- =====================================================================
-- STEP 11  Prediction: two methods on the same test set, and where the system uses it
-- =====================================================================
SELECT method, train_rows, test_rows, brier, auc, is_best FROM prediction_eval;

SELECT r.light_cond, r.collision_type, r.time_band, ROUND(r.risk * 100, 1) risk_pct, r.sample_size
FROM risk_predictions r JOIN prediction_eval e ON e.method = r.method AND e.is_best = 'Y'
WHERE r.sample_size >= 20
ORDER BY r.risk DESC FETCH FIRST 5 ROWS ONLY;

-- New accident in the riskiest condition group -> predicted risk stored + HIGH_RISK alert if above the limit
DECLARE
  l_light VARCHAR2(40);
  l_coll  VARCHAR2(60);
  l_band  VARCHAR2(10);
BEGIN
  SELECT r.light_cond, r.collision_type, r.time_band INTO l_light, l_coll, l_band
  FROM risk_predictions r JOIN prediction_eval e ON e.method = r.method AND e.is_best = 'Y'
  WHERE r.sample_size >= 20
  ORDER BY r.risk DESC FETCH FIRST 1 ROWS ONLY;

  pkg_officer.log_accident(p_user_id => 2, p_segment_id => :seg, p_day => 'Sunday',
    p_time => CASE l_band WHEN 'NIGHT' THEN '02:30' WHEN 'MORNING' THEN '08:30'
                          WHEN 'AFTERNOON' THEN '15:30' ELSE '21:30' END,
    p_severity => 'SLIGHT', p_casualties => 1, p_light => l_light, p_collision => l_coll);
  :acc := pkg_officer.g_last_accident_id;
END;
/
SELECT alert_type, message FROM accident_alerts WHERE accident_id = :acc;

-- =====================================================================
-- STEP 12 (notebook)  Ask your system: one question it can answer, one it can't
-- STEP 13 (browser)   python app/webApp.py -> FATAL + 0 casualties = red ORA-20011, then fix it
-- =====================================================================

-- =====================================================================
-- STEP 14  Live change: "Suspend after 2 unpaid critical tickets instead of 3"
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_rules AS
  c_max_casualties        CONSTANT NUMBER := 20;    -- R3: casualties allowed per accident
  c_unpaid_critical_limit CONSTANT NUMBER := 2;     -- R5: was 3
  c_high_risk_pct         CONSTANT NUMBER := 0.40;  -- prediction: risk above this raises an alert
  c_blackspot_count       CONSTANT NUMBER := 50;    -- accidents on a segment to call it a blackspot
END pkg_rules;
/
-- Recompiling pkg_rules resets package state in this session; start clean
EXEC DBMS_SESSION.RESET_PACKAGE
SET SERVEROUTPUT ON

-- New vehicle, only 2 critical tickets -> already SUSPENDED
EXEC pkg_officer.add_vehicle_to_accident(p_user_id => 2, p_accident_id => :acc, p_vehicle_type => 'Taxi', p_experience => '2-5yr');
EXEC SELECT MAX(vehicle_id) INTO :veh2 FROM accident_vehicles WHERE accident_id = :acc;
EXEC pkg_officer.issue_ticket(p_user_id => 2, p_accident_id => :acc, p_vehicle_id => :veh2, p_violation_code => 'OVERSPEED');
EXEC pkg_officer.issue_ticket(p_user_id => 2, p_accident_id => :acc, p_vehicle_id => :veh2, p_violation_code => 'OVERLOADING');
SELECT vehicle_id, reg_status FROM vehicles WHERE vehicle_id = :veh2;

-- After the demo: put the rule back to 3 (edit 06_pkg_rules_security.sql if the change should stay)