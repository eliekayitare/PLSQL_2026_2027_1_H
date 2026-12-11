-- Phase 4: tests for auth_pkg (run as CROPINS, with F5 = Run Script)
-- Expected result of each test is written above it. Tests 2-6 are SUPPOSED to
-- raise an error: that is the proof that the rule works.

-- 1. Allowed: completes successfully
DECLARE v_id NUMBER; v_role VARCHAR2(30);
BEGIN auth_pkg.check_access('admin1', 'ADMIN', v_id, v_role); END;
/
-- 2. Inactive account: ORA-20102
DECLARE v_id NUMBER; v_role VARCHAR2(30);
BEGIN auth_pkg.check_access('farmer04', 'FARMER', v_id, v_role); END;
/
-- 3. Wrong role: ORA-20103
DECLARE v_id NUMBER; v_role VARCHAR2(30);
BEGIN auth_pkg.check_access('farmer01', 'UNDERWRITER', v_id, v_role); END;
/
-- 4. Unknown user: ORA-20101
DECLARE v_id NUMBER; v_role VARCHAR2(30);
BEGIN auth_pkg.check_access('ghost', 'ADMIN', v_id, v_role); END;
/
-- 5. A farmer asking for another farmer's data: ORA-20104
BEGIN auth_pkg.check_farmer_scope('farmer01', 2); END;
/
-- 6. A Huye manager asking for a Musanze farmer: ORA-20104
BEGIN auth_pkg.check_farmer_scope('manager_huye', 11); END;
/
-- 7. A Huye manager asking for a Huye farmer: completes successfully
BEGIN auth_pkg.check_farmer_scope('manager_huye', 1); END;
/

-- Expect 5 DENIED rows (tests 2, 3, 4, 5, 6)
SELECT audit_id, action, changed_by, new_value FROM audit_log ORDER BY audit_id;
