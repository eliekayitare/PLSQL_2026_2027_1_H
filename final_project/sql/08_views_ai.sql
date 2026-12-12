-- Read-only aggregate views used by reporting and the local question-answering
-- notebook. The AI never receives SQL access to incident or staging tables.

CREATE OR REPLACE VIEW vw_incident_overview AS
SELECT COUNT(*) incident_count,
       MIN(event_time) first_event_at,
       MAX(event_time) last_event_at,
       SUM(CASE WHEN potential_duplicate_flag='Y' THEN 1 ELSE 0 END) repeated_fingerprint_count,
       SUM(CASE WHEN sl.severity_code='CRITICAL' THEN 1 ELSE 0 END) critical_count,
       SUM(CASE WHEN sl.severity_code='HIGH' THEN 1 ELSE 0 END) high_count
  FROM incidents i JOIN severity_levels sl ON sl.severity_id=i.severity_id
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1;

CREATE OR REPLACE VIEW vw_country_counts AS
SELECT NVL(c.country_code,'??') country_code,
       NVL(c.country_name,'Unknown country') country_name,
       COUNT(*) incident_count
  FROM incidents i LEFT JOIN countries c ON c.country_id=i.country_id
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1
 GROUP BY NVL(c.country_code,'??'),NVL(c.country_name,'Unknown country');

CREATE OR REPLACE VIEW vw_source_ip_counts AS
SELECT NVL(s.ip_address,'IP not recorded') source_ip,
       COUNT(*) incident_count
  FROM incidents i LEFT JOIN source_ips s ON s.source_ip_id=i.source_ip_id
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1
 GROUP BY NVL(s.ip_address,'IP not recorded');

CREATE OR REPLACE VIEW vw_host_counts AS
SELECT h.host_code, h.display_name, COUNT(*) incident_count
  FROM incidents i JOIN monitored_hosts h ON h.host_id=i.host_id
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1
 GROUP BY h.host_code,h.display_name;

CREATE OR REPLACE VIEW vw_protocol_counts AS
SELECT p.protocol_code,COUNT(*) incident_count
  FROM incidents i JOIN network_protocols p ON p.protocol_id=i.protocol_id
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1
 GROUP BY p.protocol_code;

CREATE OR REPLACE VIEW vw_attack_type_counts AS
SELECT a.type_code,a.type_label,COUNT(*) incident_count
  FROM incidents i JOIN attack_types a ON a.attack_type_id=i.attack_type_id
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1
 GROUP BY a.type_code,a.type_label;

CREATE OR REPLACE VIEW vw_destination_port_counts AS
SELECT p.protocol_code,NVL(TO_CHAR(i.destination_port),'not recorded') destination_port,
       COUNT(*) incident_count
  FROM incidents i JOIN network_protocols p ON p.protocol_id=i.protocol_id
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1
 GROUP BY p.protocol_code,i.destination_port;

CREATE OR REPLACE VIEW vw_daily_incident_counts AS
SELECT TRUNC(event_time) event_day,COUNT(*) incident_count,
       SUM(CASE WHEN sl.severity_code='CRITICAL' THEN 1 ELSE 0 END) critical_count
  FROM incidents i JOIN severity_levels sl ON sl.severity_id=i.severity_id
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1
 GROUP BY TRUNC(event_time);

CREATE OR REPLACE VIEW vw_hourly_incident_counts AS
SELECT TO_NUMBER(TO_CHAR(event_time,'HH24')) event_hour,COUNT(*) incident_count
  FROM incidents
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1
 GROUP BY TO_NUMBER(TO_CHAR(event_time,'HH24'));

CREATE OR REPLACE VIEW vw_open_incident_queue AS
SELECT i.incident_id,i.event_time,h.host_code,NVL(s.ip_address,'IP not recorded') source_ip,
       p.protocol_code,i.destination_port,c.country_name,a.type_label,sl.severity_code,st.status_code
  FROM incidents i JOIN monitored_hosts h ON h.host_id=i.host_id
  LEFT JOIN source_ips s ON s.source_ip_id=i.source_ip_id
  LEFT JOIN countries c ON c.country_id=i.country_id
  JOIN network_protocols p ON p.protocol_id=i.protocol_id
  JOIN attack_types a ON a.attack_type_id=i.attack_type_id
  JOIN severity_levels sl ON sl.severity_id=i.severity_id
  JOIN incident_statuses st ON st.status_id=i.status_id
 WHERE st.status_code IN ('NEW','INVESTIGATING')
   AND (SELECT cyber_security_pkg.assert_investigation_access() FROM dual)=1;

CREATE OR REPLACE VIEW vw_import_quality AS
SELECT b.batch_id,b.source_file,b.batch_status,b.started_at,b.completed_at,
       b.raw_row_count,b.loaded_row_count,b.rejected_row_count,b.retained_duplicate_count,
       ROUND(100*b.loaded_row_count/NULLIF(b.raw_row_count,0),2) loaded_pct,
       b.external_badfile,b.notes
  FROM import_batches b
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1;

-- Explicitly AI-safe views: aggregate data and coarse records only. A separate
-- database reader should receive SELECT on only these views.
CREATE OR REPLACE VIEW vw_ai_overview AS
SELECT incident_count,first_event_at,last_event_at,repeated_fingerprint_count,critical_count,high_count
  FROM vw_incident_overview;

CREATE OR REPLACE VIEW vw_ai_country_totals AS
SELECT country_code,country_name,incident_count FROM vw_country_counts;

CREATE OR REPLACE VIEW vw_ai_host_totals AS
SELECT host_code,incident_count FROM vw_host_counts;

CREATE OR REPLACE VIEW vw_ai_source_ip_totals AS
SELECT source_ip,incident_count FROM vw_source_ip_counts;

CREATE OR REPLACE VIEW vw_ai_protocol_totals AS
SELECT protocol_code,incident_count FROM vw_protocol_counts;

CREATE OR REPLACE VIEW vw_ai_type_totals AS
SELECT type_code,type_label,incident_count FROM vw_attack_type_counts;

CREATE OR REPLACE VIEW vw_ai_destination_ports AS
SELECT protocol_code,destination_port,incident_count FROM vw_destination_port_counts;

CREATE OR REPLACE VIEW vw_ai_daily_totals AS
SELECT event_day,incident_count,critical_count FROM vw_daily_incident_counts;

CREATE OR REPLACE VIEW vw_ai_hourly_totals AS
SELECT event_hour,incident_count FROM vw_hourly_incident_counts;

CREATE OR REPLACE VIEW vw_ai_import_quality AS
SELECT batch_id,batch_status,raw_row_count,loaded_row_count,rejected_row_count,
       retained_duplicate_count,loaded_pct FROM vw_import_quality;

CREATE OR REPLACE VIEW vw_ai_forecasts AS
SELECT forecast_id,forecast_date,predicted_value,baseline_value,warning_threshold,
       method_name,test_mae,created_at
  FROM forecasts
 WHERE (SELECT cyber_security_pkg.assert_report_access() FROM dual)=1;

COMMENT ON TABLE vw_ai_overview IS 'AI allowlist view: overall row counts and time coverage.';
COMMENT ON TABLE vw_ai_country_totals IS 'AI allowlist view: aggregate event counts by source country.';
COMMENT ON TABLE vw_ai_host_totals IS 'AI allowlist view: aggregate event counts by monitored host.';
COMMENT ON TABLE vw_ai_daily_totals IS 'AI allowlist view: aggregate daily counts for forecasting.';
COMMENT ON TABLE vw_ai_hourly_totals IS 'AI allowlist view: aggregate events by recorded source hour.';
COMMENT ON TABLE vw_ai_forecasts IS 'AI allowlist view: saved daily observation forecasts and their method metadata.';
