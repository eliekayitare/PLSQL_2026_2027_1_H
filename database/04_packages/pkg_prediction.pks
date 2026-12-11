-- =====================================================================
-- CourtEdge - PKG_PREDICTION specification
-- Run as COURTEDGE (F5).
-- Stores the results of the prediction notebook (03_prediction.ipynb).
-- Rule R8: a prediction may only use matches played BEFORE the match it
-- predicts, otherwise ORA-20014.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_prediction AS

  -- Removes earlier results so the notebook can be run again (SAVE_PREDICTION)
  PROCEDURE clear_results(p_user_id IN NUMBER);

  -- One row per method: its score on the test period
  PROCEDURE save_evaluation(p_user_id     IN NUMBER,
                            p_method      IN VARCHAR2,
                            p_test_period IN VARCHAR2,
                            p_n_obs       IN NUMBER,
                            p_mae         IN NUMBER,
                            p_rmse        IN NUMBER,
                            p_is_chosen   IN VARCHAR2);

  -- One prediction. p_target_match_id NULL = forecast for the next, unplayed match.
  -- R8: p_last_training_date must be before the target match's date.
  PROCEDURE save_prediction(p_user_id            IN NUMBER,
                            p_player_id          IN NUMBER,
                            p_target_match_id    IN NUMBER,
                            p_predicted          IN NUMBER,
                            p_method             IN VARCHAR2,
                            p_last_training_date IN DATE);

END pkg_prediction;
/
