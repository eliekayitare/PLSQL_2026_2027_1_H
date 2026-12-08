/* Task 13: Test the access check.
   I try five cases in one block. Each try calls check_access and
   prints either "allowed" or the error message, using the EXCEPTION
   section and SQLERRM, which holds the text of the last error. I
   expect the active sales officer to be allowed, the inactive sales
   officer to be stopped by R1, a customer approving a refund to be
   stopped by R2, the returns manager to be allowed, and an unknown
   user to be stopped. */

SET SERVEROUTPUT ON
DECLARE
  PROCEDURE try (p_user NUMBER, p_action VARCHAR2) IS
  BEGIN
    pkg_access.check_access(p_user, p_action);
    DBMS_OUTPUT.PUT_LINE('user ' || p_user || ' ' || p_action || ': allowed');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('user ' || p_user || ' ' || p_action || ': ' || SQLERRM);
  END try;
BEGIN
  try(2, 'CREATE_INVOICE');
  try(3, 'CREATE_INVOICE');
  try(5, 'APPROVE_REFUND');
  try(4, 'APPROVE_REFUND');
  try(99, 'CREATE_INVOICE');
END;
/