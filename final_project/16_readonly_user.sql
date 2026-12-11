
CREATE USER ai_reader IDENTIFIED BY "<password>";
GRANT CREATE SESSION TO ai_reader;

GRANT SELECT ON v_q1_requests_by_agency  TO ai_reader;
GRANT SELECT ON v_q2_requests_by_type    TO ai_reader;
GRANT SELECT ON v_q3_resolution_by_agency TO ai_reader;
GRANT SELECT ON v_q4_open_vs_closed      TO ai_reader;
GRANT SELECT ON v_q5_monthly_trend       TO ai_reader;


