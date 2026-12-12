-- Create reporting views after their base tables exist.
-- For an existing schema, run only definitions for missing views.
CREATE VIEW sl_v_monthly_violations AS
SELECT TRUNC(issue_date, 'MM') AS month_start, COUNT(*) AS violation_count
FROM sl_violations
WHERE issue_date IS NOT NULL
GROUP BY TRUNC(issue_date, 'MM')
WITH READ ONLY;

CREATE VIEW sl_v_violation_types AS
SELECT COALESCE(violation_type_code, 'UNKNOWN') AS violation_type_code,
       COUNT(*) AS violation_count
FROM sl_violations
GROUP BY COALESCE(violation_type_code, 'UNKNOWN')
WITH READ ONLY;

CREATE VIEW sl_v_case_status AS
SELECT status, COUNT(*) AS case_count
FROM sl_cases
GROUP BY status
WITH READ ONLY;

CREATE VIEW sl_v_case_overview AS
SELECT c.case_id, c.status, c.opened_at, c.response_deadline,
       v.violation_number, v.violation_type_code, v.issue_date,
       p.nyc_bin, p.borough, p.house_number, p.street
FROM sl_cases c
JOIN sl_violations v ON v.violation_id = c.violation_id
LEFT JOIN sl_properties p ON p.property_id = v.property_id
WITH READ ONLY;

PROMPT Read-only analytics views created.
