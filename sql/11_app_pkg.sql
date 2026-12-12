SET SERVEROUTPUT ON

-- 11_app_pkg.sql  -  Option B: one procedure per user action, results printed with DBMS_OUTPUT.
-- Every action passes the acting username; the role checks stay in the existing packages.

CREATE OR REPLACE PACKAGE app_pkg AS
  PROCEDURE buy_policy    (p_username VARCHAR2, p_farmer_id NUMBER, p_crop_id NUMBER,
                           p_season_id NUMBER, p_sum_insured NUMBER);           -- manager
  PROCEDURE create_claims (p_username VARCHAR2, p_season_id NUMBER);            -- admin
  PROCEDURE decide_claim  (p_username VARCHAR2, p_claim_id NUMBER,
                           p_decision VARCHAR2, p_reason VARCHAR2);              -- claims officer
  PROCEDURE update_terms  (p_username VARCHAR2, p_term_id NUMBER, p_trigger_mm NUMBER,
                           p_exit_mm NUMBER, p_max_sum NUMBER);                  -- underwriter
  PROCEDURE coop_report   (p_username VARCHAR2);                                 -- manager
END app_pkg;
/

CREATE OR REPLACE PACKAGE BODY app_pkg AS

  PROCEDURE title (p_action VARCHAR2, p_username VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE(' ' || p_action || '   (user: ' || p_username || ')');
    DBMS_OUTPUT.PUT_LINE('==================================================');
  END title;

  PROCEDURE refused IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('REFUSED: ' || SQLERRM);
  END refused;

  PROCEDURE buy_policy (p_username VARCHAR2, p_farmer_id NUMBER, p_crop_id NUMBER,
                        p_season_id NUMBER, p_sum_insured NUMBER) IS
    v_policy_id NUMBER;
  BEGIN
    title('Buy a policy', p_username);
    policy_pkg.buy_policy(p_username, p_farmer_id, p_crop_id, p_season_id,
                          p_sum_insured, v_policy_id);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('OK: policy ' || v_policy_id || ' created for farmer ' || p_farmer_id
                         || ', sum insured ' || TO_CHAR(p_sum_insured, 'FM999,999,990') || ' RWF');
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      refused;
  END buy_policy;

    PROCEDURE create_claims (p_username VARCHAR2, p_season_id NUMBER) IS
    v_count NUMBER;
  BEGIN
    title('Create claims for a season', p_username);
    claims_pkg.process_season(p_username, p_season_id, v_count);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('OK: ' || v_count || ' claims created for season ' || p_season_id);
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      refused;
  END create_claims;
  
    PROCEDURE decide_claim (p_username VARCHAR2, p_claim_id NUMBER, p_decision VARCHAR2, p_reason VARCHAR2) IS
  BEGIN
    title('Decide a claim', p_username);
    claims_pkg.decide_claim(p_username, p_claim_id, p_decision, p_reason);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('OK: claim ' || p_claim_id || ' ' || p_decision);
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      refused;
  END decide_claim;
  
  PROCEDURE update_terms (p_username VARCHAR2, p_term_id NUMBER, p_trigger_mm NUMBER, p_exit_mm NUMBER, p_max_sum NUMBER) IS       
  BEGIN
                  title('Update product terms', p_username);
          terms_pkg.update_terms(p_username, p_term_id, p_trigger_mm, p_exit_mm, p_max_sum);
    COMMIT;
        DBMS_OUTPUT.PUT_LINE('OK: terms ' || p_term_id || ' updated (trigger ' || p_trigger_mm || ' mm, exit ' || p_exit_mm || ' mm)');
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      refused;
   END update_terms;
   
    PROCEDURE coop_report (p_username VARCHAR2) IS   
  BEGIN
                     title('Cooperative report', p_username);
            report_pkg.cooperative_report(p_username);
    
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      refused;
   END coop_report;
  
  
END app_pkg;
/
SHOW ERRORS