-- Prerequisite: a DBA creates the database accounts (do not store passwords here):
--   CREATE USER CYBER_AI_READER IDENTIFIED BY "<set a strong password>";
--   GRANT CREATE SESSION TO CYBER_AI_READER;
--   CREATE USER CYBER_ANALYST_WRITER IDENTIFIED BY "<set a strong password>";
--   GRANT CREATE SESSION TO CYBER_ANALYST_WRITER;
-- Run the grants below as the schema owner. Neither account receives table DML.

GRANT SELECT ON vw_ai_overview TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_country_totals TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_source_ip_totals TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_host_totals TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_protocol_totals TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_type_totals TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_destination_ports TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_daily_totals TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_hourly_totals TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_import_quality TO CYBER_AI_READER;
GRANT SELECT ON vw_ai_forecasts TO CYBER_AI_READER;
GRANT EXECUTE ON cyber_ai_auth_pkg TO CYBER_AI_READER;

GRANT EXECUTE ON cyber_ui_pkg TO CYBER_ANALYST_WRITER;
GRANT EXECUTE ON cyber_etl_pkg TO CYBER_ANALYST_WRITER;
