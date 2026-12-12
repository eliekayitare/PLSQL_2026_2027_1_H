-- 11b_app_tests.sql  -  Option B demo: run as CROPINS with F5
SET SERVEROUTPUT ON

-- 1. Manager sees their own cooperative report (works)
EXEC app_pkg.coop_report('manager_huye');

-- 2. A farmer asks for the cooperative report (REFUSED: ORA-20103 role)
EXEC app_pkg.coop_report('farmer01');

-- 3. Inactive farmer tries to buy a policy (REFUSED: ORA-20102 inactive)
EXEC app_pkg.buy_policy('farmer04', 3, 1, 1, 100000);

-- 4. A farmer tries to create claims (REFUSED: ORA-20103 role)
EXEC app_pkg.create_claims('farmer01', 1);

-- 5. Underwriter changes terms of a started season (REFUSED: ORA-20402 locked)
EXEC app_pkg.update_terms('underwriter1', 1, 400, 350, 300000);