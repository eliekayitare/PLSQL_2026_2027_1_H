-- Idempotent reference-data seed. Safe to run again.
MERGE INTO app_roles d USING (
  SELECT 'SECURITY_ANALYST' role_code, 'Security Analyst' role_name, 'Review events, add investigation notes, change investigation status, and run incident reports.' description FROM dual UNION ALL
  SELECT 'IT_ADMIN', 'IT Administrator', 'Manage monitored hosts and incident status; review service and port exposure.' FROM dual UNION ALL
  SELECT 'SYSTEM_ADMIN', 'System Administrator', 'Manage users and role assignments, import data, and maintain reference data.' FROM dual UNION ALL
  SELECT 'DECISION_MAKER', 'Decision Maker', 'Read aggregate dashboards, findings, and forecasts.' FROM dual UNION ALL
  SELECT 'DATA_IMPORTER', 'Data Importer', 'Load source files into staging and run the controlled PL/SQL cleaning workflow.' FROM dual
) s ON (d.role_code=s.role_code)
WHEN MATCHED THEN UPDATE SET d.role_name=s.role_name, d.description=s.description
WHEN NOT MATCHED THEN INSERT (role_code,role_name,description) VALUES (s.role_code,s.role_name,s.description);

MERGE INTO network_protocols d USING (
  SELECT 'TCP' protocol_code, 'Transmission Control Protocol' description FROM dual UNION ALL
  SELECT 'UDP', 'User Datagram Protocol' FROM dual UNION ALL
  SELECT 'ICMP', 'Internet Control Message Protocol' FROM dual
) s ON (d.protocol_code=s.protocol_code)
WHEN MATCHED THEN UPDATE SET d.description=s.description
WHEN NOT MATCHED THEN INSERT (protocol_code,description) VALUES (s.protocol_code,s.description);

MERGE INTO incident_statuses d USING (
  SELECT 'NEW' status_code, 'New' status_label, 'N' terminal_flag FROM dual UNION ALL
  SELECT 'INVESTIGATING', 'Investigating', 'N' FROM dual UNION ALL
  SELECT 'RESOLVED', 'Resolved', 'N' FROM dual UNION ALL
  SELECT 'CLOSED', 'Closed', 'Y' FROM dual
) s ON (d.status_code=s.status_code)
WHEN MATCHED THEN UPDATE SET d.status_label=s.status_label, d.terminal_flag=s.terminal_flag
WHEN NOT MATCHED THEN INSERT (status_code,status_label,terminal_flag) VALUES (s.status_code,s.status_label,s.terminal_flag);

MERGE INTO severity_levels d USING (
  SELECT 'LOW' severity_code, 1 rank_value, 'No monitored service port or elevated protocol signal.' description FROM dual UNION ALL
  SELECT 'MEDIUM', 2, 'A port is present, or the event uses UDP or ICMP.' FROM dual UNION ALL
  SELECT 'HIGH', 3, 'A commonly exposed database, file-sharing, or remote-management service was targeted.' FROM dual UNION ALL
  SELECT 'CRITICAL', 4, 'SSH, Telnet, or Remote Desktop management port was targeted.' FROM dual
) s ON (d.severity_code=s.severity_code)
WHEN MATCHED THEN UPDATE SET d.rank_value=s.rank_value, d.description=s.description
WHEN NOT MATCHED THEN INSERT (severity_code,rank_value,description) VALUES (s.severity_code,s.rank_value,s.description);

MERGE INTO attack_types d USING (SELECT 'UNKNOWN' type_code, 'Unclassified / missing in source' type_label, NULL source_value FROM dual) s
ON (d.type_code=s.type_code)
WHEN MATCHED THEN UPDATE SET d.type_label=s.type_label
WHEN NOT MATCHED THEN INSERT (type_code,type_label,source_value) VALUES (s.type_code,s.type_label,s.source_value);

BEGIN
  FOR i IN 0..13 LOOP
    MERGE INTO attack_types d
    USING (SELECT 'TYPE_'||TO_CHAR(i) type_code, 'Source event type '||TO_CHAR(i) type_label, TO_CHAR(i) source_value FROM dual) s
       ON (d.type_code=s.type_code)
    WHEN MATCHED THEN UPDATE SET d.type_label=s.type_label, d.source_value=s.source_value
    WHEN NOT MATCHED THEN INSERT (type_code,type_label,source_value)
         VALUES (s.type_code,s.type_label,s.source_value);
  END LOOP;
END;
/

MERGE INTO monitored_hosts d USING (
  SELECT 'groucho-tokyo' host_code, 'Groucho Tokyo' display_name FROM dual UNION ALL
  SELECT 'groucho-oregon','Groucho Oregon' FROM dual UNION ALL
  SELECT 'groucho-us-east','Groucho US East' FROM dual UNION ALL
  SELECT 'groucho-singapore','Groucho Singapore' FROM dual UNION ALL
  SELECT 'groucho-sa','Groucho South America' FROM dual UNION ALL
  SELECT 'groucho-norcal','Groucho Northern California' FROM dual UNION ALL
  SELECT 'zeppo-norcal','Zeppo Northern California' FROM dual UNION ALL
  SELECT 'groucho-eu','Groucho Europe' FROM dual UNION ALL
  SELECT 'groucho-sydney','Groucho Sydney' FROM dual
) s ON (LOWER(d.host_code)=LOWER(s.host_code))
WHEN MATCHED THEN UPDATE SET d.display_name=s.display_name
WHEN NOT MATCHED THEN INSERT (host_code,display_name) VALUES (s.host_code,s.display_name);

COMMIT;
