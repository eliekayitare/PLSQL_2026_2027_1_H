
CREATE OR REPLACE VIEW v_pred_train AS
SELECT agency_id, service_type_id, resolution_hours,
       CAST(requested_at AS DATE) - DATE '2025-01-01' AS day_no
FROM v_resolution_clean
WHERE requested_at < TIMESTAMP '2025-10-01 00:00:00';

CREATE OR REPLACE VIEW v_pred_test AS
SELECT agency_id, service_type_id, resolution_hours,
       CAST(requested_at AS DATE) - DATE '2025-01-01' AS day_no
FROM v_resolution_clean
WHERE requested_at >= TIMESTAMP '2025-10-01 00:00:00';

CREATE OR REPLACE VIEW v_pred_models AS
SELECT agency_id, service_type_id, COUNT(*) n,
       MEDIAN(resolution_hours) med_hours,
       REGR_SLOPE(resolution_hours, day_no) slope,
       REGR_INTERCEPT(resolution_hours, day_no) intercept
FROM v_pred_train
GROUP BY agency_id, service_type_id
HAVING COUNT(*) >= 30;

CREATE OR REPLACE VIEW v_pred_errors AS
SELECT t.resolution_hours actual,
       m.med_hours pred_median,
       GREATEST(0, NVL(m.intercept + m.slope * t.day_no, m.med_hours)) pred_reg
FROM v_pred_test t
JOIN v_pred_models m ON m.agency_id = t.agency_id
                    AND m.service_type_id = t.service_type_id;

SELECT 'MEDIAN' method, COUNT(*) test_rows,
       ROUND(AVG(ABS(actual - pred_median)), 2) mae_hours,
       ROUND(SQRT(AVG(POWER(actual - pred_median, 2))), 2) rmse_hours
FROM v_pred_errors
UNION ALL
SELECT 'REGRESSION', COUNT(*),
       ROUND(AVG(ABS(actual - pred_reg)), 2),
       ROUND(SQRT(AVG(POWER(actual - pred_reg, 2))), 2)
FROM v_pred_errors;