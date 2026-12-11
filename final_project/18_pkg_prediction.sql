
CREATE OR REPLACE PACKAGE pkg_predict AS
  PROCEDURE build_predictions(p_user_id IN NUMBER);
  FUNCTION  estimate_hours(p_agency_id IN NUMBER, p_service_type_id IN NUMBER) RETURN NUMBER;
  PROCEDURE estimate_resolution(p_user_id IN NUMBER, p_service_name IN VARCHAR2,
                                p_agency_name IN VARCHAR2);
END pkg_predict;
/
CREATE OR REPLACE PACKAGE BODY pkg_predict AS
  PROCEDURE build_predictions(p_user_id IN NUMBER) IS
    v_n NUMBER; v_mae_med NUMBER; v_rmse_med NUMBER; v_mae_reg NUMBER; v_rmse_reg NUMBER;
    v_best VARCHAR2(30); v_stored NUMBER;
  BEGIN
    pkg_access.check_access(p_user_id, 'VIEW_REPORTS');
    IF pkg_access.get_role <> 'ADMIN' THEN
      RAISE_APPLICATION_ERROR(-20002, 'Only an administrator can rebuild predictions (rule R8).');
    END IF;

    SELECT COUNT(*),
           AVG(ABS(actual - pred_median)), SQRT(AVG(POWER(actual - pred_median, 2))),
           AVG(ABS(actual - pred_reg)),    SQRT(AVG(POWER(actual - pred_reg, 2)))
      INTO v_n, v_mae_med, v_rmse_med, v_mae_reg, v_rmse_reg
      FROM v_pred_errors;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR(-20018, 'No test data is available to compare the prediction methods.');
    END IF;

    IF v_mae_med <= v_mae_reg THEN v_best := 'MEDIAN'; ELSE v_best := 'REGRESSION'; END IF;

    DELETE FROM predictions;
    DELETE FROM prediction_eval;

    INSERT INTO prediction_eval (method, test_rows, mae_hours, rmse_hours, is_selected)
    VALUES ('MEDIAN', v_n, ROUND(v_mae_med, 2), ROUND(v_rmse_med, 2),
            CASE WHEN v_best = 'MEDIAN' THEN 'Y' ELSE 'N' END);
    INSERT INTO prediction_eval (method, test_rows, mae_hours, rmse_hours, is_selected)
    VALUES ('REGRESSION', v_n, ROUND(v_mae_reg, 2), ROUND(v_rmse_reg, 2),
            CASE WHEN v_best = 'REGRESSION' THEN 'Y' ELSE 'N' END);

    INSERT INTO predictions (service_type_id, agency_id, method, predicted_hours)
    SELECT service_type_id, agency_id, 'MEDIAN', ROUND(MEDIAN(resolution_hours), 2)
    FROM v_resolution_clean
    GROUP BY agency_id, service_type_id
    HAVING COUNT(*) >= 30;

    INSERT INTO predictions (service_type_id, agency_id, method, predicted_hours)
    SELECT service_type_id, agency_id, 'REGRESSION',
           ROUND(GREATEST(0, REGR_INTERCEPT(resolution_hours, day_no)
                             + REGR_SLOPE(resolution_hours, day_no) * 365), 2)
    FROM (SELECT agency_id, service_type_id, resolution_hours,
                 CAST(requested_at AS DATE) - DATE '2025-01-01' AS day_no
          FROM v_resolution_clean)
    GROUP BY agency_id, service_type_id
    HAVING COUNT(*) >= 30 AND REGR_SLOPE(resolution_hours, day_no) IS NOT NULL;

    SELECT COUNT(*) INTO v_stored FROM predictions;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Prediction methods compared on ' || v_n || ' test requests:');
    DBMS_OUTPUT.PUT_LINE('  MEDIAN      MAE ' || ROUND(v_mae_med, 1) || ' h, RMSE ' || ROUND(v_rmse_med, 1) || ' h');
    DBMS_OUTPUT.PUT_LINE('  REGRESSION  MAE ' || ROUND(v_mae_reg, 1) || ' h, RMSE ' || ROUND(v_rmse_reg, 1) || ' h');
    DBMS_OUTPUT.PUT_LINE('Selected method (lower MAE): ' || v_best);
    DBMS_OUTPUT.PUT_LINE(v_stored || ' predictions stored.');
  END build_predictions;

  FUNCTION estimate_hours(p_agency_id IN NUMBER, p_service_type_id IN NUMBER) RETURN NUMBER IS
    v_method VARCHAR2(30); v_hours NUMBER;
  BEGIN
    SELECT method INTO v_method FROM prediction_eval WHERE is_selected = 'Y' AND ROWNUM = 1;
    SELECT predicted_hours INTO v_hours FROM predictions
     WHERE agency_id = p_agency_id AND service_type_id = p_service_type_id AND method = v_method;
    RETURN v_hours;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RETURN NULL;
  END estimate_hours;

  PROCEDURE estimate_resolution(p_user_id IN NUMBER, p_service_name IN VARCHAR2,
                                p_agency_name IN VARCHAR2) IS
    v_type NUMBER; v_agency NUMBER; v_target NUMBER; v_hours NUMBER; v_method VARCHAR2(30);
  BEGIN
    pkg_access.check_access(p_user_id, 'VIEW_REPORTS');
    BEGIN
      SELECT service_type_id, target_days INTO v_type, v_target
      FROM service_types WHERE service_name = p_service_name;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20011, 'Service type "' || p_service_name || '" does not exist (rule R2).');
    END;
    BEGIN
      SELECT agency_id INTO v_agency FROM agencies WHERE agency_name = p_agency_name;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20011, 'Agency "' || p_agency_name || '" does not exist (rule R2).');
    END;
    v_hours := estimate_hours(v_agency, v_type);
    IF v_hours IS NULL THEN
      DBMS_OUTPUT.PUT_LINE('No prediction available: too few past closed requests of this type for this agency.');
      RETURN;
    END IF;
    SELECT method INTO v_method FROM prediction_eval WHERE is_selected = 'Y' AND ROWNUM = 1;
    DBMS_OUTPUT.PUT_LINE('Estimated time to resolve: ' || ROUND(v_hours, 1) || ' hours (about ' ||
                         ROUND(v_hours / 24, 1) || ' days), method ' || v_method || '.');
    IF v_target IS NOT NULL AND v_hours > v_target * 24 THEN
      DBMS_OUTPUT.PUT_LINE('WARNING: the estimate is longer than the ' || v_target ||
                           '-day target, so this request is likely to be late.');
    END IF;
  END estimate_resolution;
END pkg_predict;
/


