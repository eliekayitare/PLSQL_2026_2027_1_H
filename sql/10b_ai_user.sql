-- 10b_ai_user.sql
-- Run as SYSTEM, in the same database (PDB) as CROPINS.
-- Creates a read-only account for the "Ask your system" AI feature.
-- It can read the 5 v_ai_ views only: no tables, no changes.

CREATE USER cropins_ai IDENTIFIED BY "<password>";

GRANT CREATE SESSION TO cropins_ai;

GRANT SELECT ON cropins.v_ai_district_risk TO cropins_ai;

GRANT SELECT ON cropins.v_ai_payouts TO cropins_ai;
GRANT SELECT ON cropins.v_ai_cap_scenarios TO cropins_ai;
GRANT SELECT ON cropins.v_ai_payouts_by_year TO cropins_ai;
GRANT SELECT ON cropins.v_ai_prediction TO cropins_ai;