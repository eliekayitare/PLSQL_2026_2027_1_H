-- =====================================================================
-- CourtEdge - PKG_SCOUTING body
-- Run as COURTEDGE (F5), after pkg_scouting.pks.
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_scouting AS

  g_last_report_id scouting_reports.report_id%TYPE;

  FUNCTION last_report_id RETURN NUMBER IS
  BEGIN
    RETURN g_last_report_id;
  END last_report_id;

  PROCEDURE submit_report(p_user_id        IN NUMBER,
                          p_player_id      IN NUMBER,
                          p_rating         IN NUMBER,
                          p_recommendation IN VARCHAR2,
                          p_strengths      IN VARCHAR2 DEFAULT NULL,
                          p_weaknesses     IN VARCHAR2 DEFAULT NULL) IS
    l_player_name VARCHAR2(130);
  BEGIN
    pkg_security.check_access(p_user_id, 'SUBMIT_REPORT');

    BEGIN
      SELECT first_name || ' ' || last_name INTO l_player_name
      FROM   players WHERE player_id = p_player_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
          'Player ' || p_player_id || ' does not exist.');
    END;

    IF p_rating IS NULL OR p_rating NOT BETWEEN pkg_rules.c_rating_min AND pkg_rules.c_rating_max THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'Rating must be between ' || pkg_rules.c_rating_min || ' and ' || pkg_rules.c_rating_max ||
        ' (you entered ' || NVL(TO_CHAR(p_rating), 'nothing') || ').');
    END IF;

    IF UPPER(p_recommendation) NOT IN ('SIGN', 'MONITOR', 'NOT_SUITABLE') OR p_recommendation IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'Recommendation must be SIGN, MONITOR or NOT_SUITABLE.');
    END IF;

    -- The status is set to PENDING_REVIEW automatically (default now, trigger T4 later)
    INSERT INTO scouting_reports (player_id, scout_id, rating, strengths, weaknesses, recommendation)
    VALUES (p_player_id, p_user_id, p_rating, p_strengths, p_weaknesses, UPPER(p_recommendation))
    RETURNING report_id INTO g_last_report_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Scouting report ' || g_last_report_id || ' on ' || l_player_name ||
                         ' submitted (rating ' || p_rating || ', ' || UPPER(p_recommendation) ||
                         '). Waiting for review.');
  END submit_report;

  PROCEDURE review_report(p_user_id   IN NUMBER,
                          p_report_id IN NUMBER,
                          p_decision  IN VARCHAR2,
                          p_comment   IN VARCHAR2 DEFAULT NULL) IS
    l_status   scouting_reports.status%TYPE;
    l_decision VARCHAR2(20) := UPPER(p_decision);
  BEGIN
    pkg_security.check_access(p_user_id, 'REVIEW_REPORT');

    IF l_decision NOT IN ('APPROVED', 'REJECTED') OR l_decision IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'Decision must be APPROVED or REJECTED.');
    END IF;

    BEGIN
      SELECT status INTO l_status
      FROM   scouting_reports WHERE report_id = p_report_id
      FOR UPDATE;                                -- nobody else can review it at the same time
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
          'Scouting report ' || p_report_id || ' does not exist.');
    END;

    IF l_status <> 'PENDING_REVIEW' THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_status,
        'Scouting report ' || p_report_id || ' was already ' || LOWER(l_status) ||
        '. A report can only be reviewed once.');
    END IF;

    UPDATE scouting_reports
    SET    status = l_decision, reviewed_by = p_user_id,
           reviewed_at = SYSTIMESTAMP, review_comment = p_comment
    WHERE  report_id = p_report_id;

    -- The decision itself goes to the history
    pkg_audit.log_action(p_action    => CASE l_decision WHEN 'APPROVED' THEN 'APPROVE' ELSE 'REJECT' END,
                         p_table     => 'SCOUTING_REPORTS',
                         p_record_id => p_report_id,
                         p_old_value => l_status,
                         p_new_value => l_decision || CASE WHEN p_comment IS NOT NULL THEN ': ' || p_comment END);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Scouting report ' || p_report_id || ' ' || LOWER(l_decision) || '.');
  END review_report;

END pkg_scouting;
/
