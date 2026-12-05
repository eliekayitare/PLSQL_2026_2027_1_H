
-- Agencies: trim spaces and make the " - " format consistent
INSERT INTO agencies (agency_name)
SELECT DISTINCT REGEXP_REPLACE(TRIM(agency_responsible), '\s*-\s*', ' - ')
FROM stg_philly311_ext
WHERE agency_responsible IS NOT NULL;

-- Service types: one row per name, with the most common target in days
INSERT INTO service_types (service_name, service_code, target_days)
SELECT TRIM(service_name),
       MAX(service_code),
       NULLIF(STATS_MODE(TO_NUMBER(REGEXP_SUBSTR(service_notice, '\d+'))), 0)
FROM stg_philly311_ext
WHERE service_name IS NOT NULL
GROUP BY TRIM(service_name);

-- Areas: ZIP codes standardised to 5 digits
INSERT INTO areas (zipcode)
SELECT DISTINCT SUBSTR(TRIM(zipcode), 1, 5)
FROM stg_philly311_ext
WHERE zipcode IS NOT NULL;

-- Demo users (invented accounts for testing your rules)
INSERT INTO users (username, full_name, role_id, agency_id, is_active)
VALUES ('admin1', 'Demo Administrator',
        (SELECT role_id FROM roles WHERE role_name = 'ADMIN'), NULL, 'Y');
INSERT INTO users (username, full_name, role_id, agency_id, is_active)
VALUES ('analyst1', 'Demo Analyst',
        (SELECT role_id FROM roles WHERE role_name = 'ANALYST'), NULL, 'Y');
INSERT INTO users (username, full_name, role_id, agency_id, is_active)
VALUES ('officer_streets', 'Streets Officer',
        (SELECT role_id FROM roles WHERE role_name = 'AGENCY_OFFICER'),
        (SELECT agency_id FROM agencies WHERE agency_name = 'Streets Department'), 'Y');
INSERT INTO users (username, full_name, role_id, agency_id, is_active)
VALUES ('officer_police', 'Police Officer',
        (SELECT role_id FROM roles WHERE role_name = 'AGENCY_OFFICER'),
        (SELECT agency_id FROM agencies WHERE agency_name = 'Police Department'), 'Y');
INSERT INTO users (username, full_name, role_id, agency_id, is_active)
VALUES ('officer_inactive', 'Former Officer',
        (SELECT role_id FROM roles WHERE role_name = 'AGENCY_OFFICER'),
        (SELECT agency_id FROM agencies WHERE agency_name = 'Streets Department'), 'N');
COMMIT;

SELECT 'agencies' t, COUNT(*) n FROM agencies
UNION ALL SELECT 'service_types', COUNT(*) FROM service_types
UNION ALL SELECT 'areas', COUNT(*) FROM areas
UNION ALL SELECT 'users', COUNT(*) FROM users;