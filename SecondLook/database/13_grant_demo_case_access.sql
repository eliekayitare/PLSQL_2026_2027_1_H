-- Run as SECONDLOOK after a DBA provisions the six dedicated test logins
-- and phase3_enroll_demo_users.sql enrolls them. Review before applying.
WHENEVER SQLERROR EXIT FAILURE

GRANT EXECUTE ON sl_case_api TO sl_demo_sup;
GRANT EXECUTE ON sl_case_api TO sl_demo_insp;
GRANT EXECUTE ON sl_case_api TO sl_demo_review;
GRANT EXECUTE ON sl_case_api TO sl_demo_owner;
GRANT EXECUTE ON sl_case_api TO sl_demo_owner_b;
GRANT EXECUTE ON sl_case_api TO sl_demo_inactive;
