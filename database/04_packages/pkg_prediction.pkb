-- =====================================================================
-- CourtEdge - PKG_PREDICTION body
-- Run as COURTEDGE (F5), after pkg_prediction.pks.
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_prediction AS

  PROCEDURE clear_results(p_user_id IN NUMBER) IS
    l_rows NUMBER;
  BEGIN
    pkg_security.check_access(p_user_id, 'SAVE_PREDICTION');
    DELETE FROM predictions;
    l_rows := SQL%ROWCOUNT;
    DELETE FROM prediction_eval;
    pkg_audit.log_action('DELETE', 'PREDICTIONS', NULL, l_rows || ' predictions', 'cleared before a new run');
    COMMIT;
  END clear_results;

  PROCEDURE save_evaluation(p_user_id     IN NUMBER,
                            p_method      IN VARCHAR2,
                            p_test_period IN VARCHAR2,
                            p_n_obs       IN NUMBER,
                            p_mae         IN NUMBER,
                            p_rmse        IN NUMBER,
                            p_is_chosen   IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'SAVE_PREDICTION');
    INSERT INTO prediction_eval (method, test_period, n_obs, mae, rmse, is_chosen)
    VALUES (UPPER(p_method), p_test_period, p_n_obs, ROUND(p_mae, 4), ROUND(p_rmse, 4), UPPER(p_is_chosen));
    pkg_audit.log_action('INSERT', 'PREDICTION_EVAL', NULL, NULL,
                         UPPER(p_method) || ' ' || p_test_period || ': MAE ' || ROUND(p_mae, 4) ||
                         ', RMSE ' || ROUND(p_rmse, 4) ||
                         CASE WHEN UPPER(p_is_chosen) = 'Y' THEN ' (chosen)' END);
    COMMIT;
  END save_evaluation;

  PROCEDURE save_prediction(p_user_id            IN NUMBER,
                            p_player_id          IN NUMBER,
                            p_target_match_id    IN NUMBER,
                            p_predicted          IN NUMBER,
                            p_method             IN VARCHAR2,
                            p_last_training_date IN DATE) IS
    l_match_date matches.match_date%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'SAVE_PREDICTION');

    IF p_predicted IS NULL OR p_last_training_date IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'A prediction needs a value and the date of the last match used.');
    END IF;

    -- R8: the prediction may only use matches played before the target match
    IF p_target_match_id IS NOT NULL THEN
      BEGIN
        SELECT match_date INTO l_match_date FROM matches WHERE match_id = p_target_match_id;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
            'Match ' || p_target_match_id || ' does not exist.');
      END;

      IF p_last_training_date >= l_match_date THEN
        RAISE_APPLICATION_ERROR(pkg_rules.c_err_prediction_leak,
          'Invalid prediction for match ' || p_target_match_id || ' (' ||
          TO_CHAR(l_match_date, 'DD-MON-YYYY') || '): it uses data up to ' ||
          TO_CHAR(p_last_training_date, 'DD-MON-YYYY') ||
          '. A prediction may only use matches played before the match it predicts.');
      END IF;
    END IF;

    INSERT INTO predictions (player_id, target_match_id, predicted_attack_eff, method, last_training_date)
    VALUES (p_player_id, p_target_match_id, ROUND(p_predicted, 3), UPPER(p_method), p_last_training_date);
    -- no COMMIT here: the notebook saves thousands of rows and commits once at the end
  END save_prediction;

END pkg_prediction;
/
