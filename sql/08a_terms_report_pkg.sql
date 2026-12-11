-- Phase 4: underwriter procedure + report with an explicit cursor (run as CROPINS with F5, once)

CREATE OR REPLACE PACKAGE terms_pkg AS
  PROCEDURE update_terms (p_username IN VARCHAR2, p_term_id IN NUMBER,
                          p_trigger_mm IN NUMBER, p_exit_mm IN NUMBER, p_max_sum IN NUMBER);
END terms_pkg;
/

CREATE OR REPLACE PACKAGE BODY terms_pkg AS
  PROCEDURE update_terms (p_username IN VARCHAR2, p_term_id IN NUMBER,
                          p_trigger_mm IN NUMBER, p_exit_mm IN NUMBER, p_max_sum IN NUMBER) IS
    v_uid  NUMBER;
    v_role VARCHAR2(30);
  BEGIN
    auth_pkg.check_access(p_username, 'UNDERWRITER', v_uid, v_role);
    IF p_trigger_mm <= p_exit_mm THEN
      RAISE_APPLICATION_ERROR(-20501, 'Trigger must be greater than exit.');
    END IF;
    IF p_max_sum <= 0 THEN
      RAISE_APPLICATION_ERROR(-20502, 'Maximum sum insured must be positive.');
    END IF;
    UPDATE product_term
       SET trigger_mm = p_trigger_mm, exit_mm = p_exit_mm, max_sum_insured = p_max_sum
     WHERE term_id = p_term_id;       -- trg_term_freeze blocks it if the season started
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20503, 'Term ' || p_term_id || ' not found.');
    END IF;
  END update_terms;
END terms_pkg;
/

CREATE OR REPLACE PACKAGE report_pkg AS
  PROCEDURE cooperative_report (p_username IN VARCHAR2);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
  PROCEDURE cooperative_report (p_username IN VARCHAR2) IS
    v_uid  NUMBER;
    v_role VARCHAR2(30);
    v_coop NUMBER;
    CURSOR c_rep (p_coop NUMBER) IS
      SELECT co.coop_name,
             COUNT(DISTINCT p.policy_id)  AS policies,
             COUNT(cl.claim_id)           AS claims,
             NVL(SUM(cl.payout_amount),0) AS payout
        FROM cooperative co
        JOIN farmer f ON f.cooperative_id = co.cooperative_id
        JOIN policy p ON p.farmer_id = f.farmer_id
        LEFT JOIN claim cl ON cl.policy_id = p.policy_id
       WHERE p_coop IS NULL OR co.cooperative_id = p_coop
       GROUP BY co.coop_name
       ORDER BY co.coop_name;
    r c_rep%ROWTYPE;
  BEGIN
    auth_pkg.check_access(p_username, 'ADMIN,MANAGER,CLAIMS_OFFICER,UNDERWRITER', v_uid, v_role);
    IF v_role = 'MANAGER' THEN       -- a manager only sees their own cooperative
      SELECT cooperative_id INTO v_coop FROM user_account WHERE user_id = v_uid;
    END IF;
    OPEN c_rep(v_coop);
    LOOP
      FETCH c_rep INTO r;
      EXIT WHEN c_rep%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(RPAD(r.coop_name, 42) || ' policies=' || r.policies ||
                           ' claims=' || r.claims || ' payout=' || r.payout);
    END LOOP;
    CLOSE c_rep;
  END cooperative_report;
END report_pkg;
/
SHOW ERRORS
