-- ============================================================
-- File: 08_forecasting.sql
-- Purpose: Compare seasonal-average and linear-trend forecasts
-- ============================================================

SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

CREATE OR REPLACE PACKAGE PKG_FORECASTING AS
    PROCEDURE initialize_methods;

    PROCEDURE run_comparison (
        p_station_code IN VARCHAR2,
        p_horizon_months IN PLS_INTEGER DEFAULT 6
    );
END PKG_FORECASTING;
/

CREATE OR REPLACE PACKAGE BODY PKG_FORECASTING AS
    PROCEDURE initialize_methods IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN');

        MERGE INTO FORECAST_METHODS target
        USING (
            SELECT 'SEASONAL_AVERAGE' AS method_code,
                   'Seasonal monthly average' AS method_name,
                   'Uses the average of prior monthly readings from the same calendar month.' AS description
            FROM dual
            UNION ALL
            SELECT 'LINEAR_TREND',
                   'Linear trend regression',
                   'Fits a least-squares line to historical monthly average readings.'
            FROM dual
        ) source
        ON (target.method_code = source.method_code)
        WHEN NOT MATCHED THEN
            INSERT (method_code, method_name, description, is_active)
            VALUES (source.method_code, source.method_name, source.description, 'Y');
    END initialize_methods;

    PROCEDURE run_comparison (
        p_station_code IN VARCHAR2,
        p_horizon_months IN PLS_INTEGER DEFAULT 6
    ) IS
        TYPE t_date_tab IS TABLE OF DATE INDEX BY PLS_INTEGER;
        TYPE t_number_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

        l_months t_date_tab;
        l_levels t_number_tab;
        l_month_count PLS_INTEGER := 0;
        l_validation_start PLS_INTEGER;
        l_validation_count PLS_INTEGER;
        l_station_id STATIONS.station_id%TYPE;
        l_seasonal_method_id FORECAST_METHODS.method_id%TYPE;
        l_linear_method_id FORECAST_METHODS.method_id%TYPE;
        l_seasonal_mae NUMBER;
        l_seasonal_rmse NUMBER;
        l_seasonal_mape NUMBER;
        l_linear_mae NUMBER;
        l_linear_rmse NUMBER;
        l_linear_mape NUMBER;
        l_seasonal_abs_sum NUMBER := 0;
        l_seasonal_sq_sum NUMBER := 0;
        l_seasonal_pct_sum NUMBER := 0;
        l_seasonal_pct_count PLS_INTEGER := 0;
        l_linear_abs_sum NUMBER := 0;
        l_linear_sq_sum NUMBER := 0;
        l_linear_pct_sum NUMBER := 0;
        l_linear_pct_count PLS_INTEGER := 0;
        l_seasonal_prediction NUMBER;
        l_linear_prediction NUMBER;
        l_method_run_id FORECAST_RUNS.run_id%TYPE;
        l_target_month DATE;
        l_forecast_value NUMBER;
        l_holdout_count PLS_INTEGER;

        CURSOR c_monthly(p_station_id NUMBER) IS
            SELECT TRUNC(r.observed_at, 'MM') AS month_start,
                   ROUND(AVG(r.water_level_m), 4) AS average_level_m
            FROM WATER_LEVEL_READINGS r
            JOIN DATA_SOURCES ds ON ds.source_id = r.source_id
            WHERE r.station_id = p_station_id
              AND ds.source_type = 'TELEMETRY'
            GROUP BY TRUNC(r.observed_at, 'MM')
            ORDER BY month_start;

        FUNCTION seasonal_prediction(
            p_target_month IN DATE,
            p_training_count IN PLS_INTEGER
        ) RETURN NUMBER IS
            l_sum NUMBER := 0;
            l_count PLS_INTEGER := 0;
        BEGIN
            FOR j IN 1 .. p_training_count LOOP
                IF EXTRACT(MONTH FROM l_months(j))
                   = EXTRACT(MONTH FROM p_target_month) THEN
                    l_sum := l_sum + l_levels(j);
                    l_count := l_count + 1;
                END IF;
            END LOOP;

            IF l_count > 0 THEN
                RETURN l_sum / l_count;
            END IF;

            FOR j IN 1 .. p_training_count LOOP
                l_sum := l_sum + l_levels(j);
            END LOOP;

            RETURN l_sum / p_training_count;
        END seasonal_prediction;

        FUNCTION linear_prediction(
            p_target_month IN DATE,
            p_training_count IN PLS_INTEGER
        ) RETURN NUMBER IS
            l_sum_x NUMBER := 0;
            l_sum_y NUMBER := 0;
            l_sum_x_squared NUMBER := 0;
            l_sum_xy NUMBER := 0;
            l_count PLS_INTEGER := 0;
            l_x NUMBER;
            l_denominator NUMBER;
            l_slope NUMBER;
            l_intercept NUMBER;
        BEGIN
            FOR j IN 1 .. p_training_count LOOP
                l_x := MONTHS_BETWEEN(l_months(j), DATE '2000-01-01');
                l_sum_x := l_sum_x + l_x;
                l_sum_y := l_sum_y + l_levels(j);
                l_sum_x_squared := l_sum_x_squared + l_x * l_x;
                l_sum_xy := l_sum_xy + l_x * l_levels(j);
                l_count := l_count + 1;
            END LOOP;

            l_denominator :=
                l_count * l_sum_x_squared - l_sum_x * l_sum_x;

            IF l_count < 2 OR l_denominator = 0 THEN
                RETURN l_sum_y / l_count;
            END IF;

            l_slope :=
                (l_count * l_sum_xy - l_sum_x * l_sum_y)
                / l_denominator;
            l_intercept := (l_sum_y - l_slope * l_sum_x) / l_count;
            l_x := MONTHS_BETWEEN(p_target_month, DATE '2000-01-01');

            RETURN l_intercept + l_slope * l_x;
        END linear_prediction;

        PROCEDURE save_method_forecasts (
            p_method_id IN NUMBER,
            p_method_code IN VARCHAR2,
            p_mae IN NUMBER,
            p_rmse IN NUMBER,
            p_mape IN NUMBER
        ) IS
        BEGIN
            INSERT INTO FORECAST_RUNS (
                method_id,
                station_id,
                initiated_by_user_id,
                run_status,
                training_start,
                training_end,
                forecast_origin,
                training_records,
                mae,
                rmse,
                mape
            )
            VALUES (
                p_method_id,
                l_station_id,
                PKG_SECURITY.current_user_id,
                'RUNNING',
                l_months(1),
                l_months(l_month_count),
                SYSTIMESTAMP,
                l_month_count,
                ROUND(p_mae, 6),
                ROUND(p_rmse, 6),
                ROUND(p_mape, 6)
            )
            RETURNING run_id INTO l_method_run_id;

            FOR h IN 1 .. p_horizon_months LOOP
                l_target_month := ADD_MONTHS(l_months(l_month_count), h);

                IF p_method_code = 'SEASONAL_AVERAGE' THEN
                    l_forecast_value :=
                        seasonal_prediction(l_target_month, l_month_count);
                ELSE
                    l_forecast_value :=
                        linear_prediction(l_target_month, l_month_count);
                END IF;

                INSERT INTO FORECASTS (
                    run_id,
                    target_at,
                    predicted_level_m,
                    lower_bound_m,
                    upper_bound_m,
                    confidence_level
                )
                VALUES (
                    l_method_run_id,
                    l_target_month,
                    ROUND(l_forecast_value, 8),
                    ROUND(l_forecast_value - 1.96 * p_rmse, 8),
                    ROUND(l_forecast_value + 1.96 * p_rmse, 8),
                    95
                );
            END LOOP;

            UPDATE FORECAST_RUNS
            SET run_status = 'COMPLETED'
            WHERE run_id = l_method_run_id;

            PKG_SECURITY.write_audit(
                'FORECAST',
                'FORECAST_RUNS',
                TO_CHAR(l_method_run_id),
                NULL,
                'method=' || p_method_code
                    || '; MAE=' || ROUND(p_mae, 6)
                    || '; RMSE=' || ROUND(p_rmse, 6)
                    || '; MAPE=' || ROUND(p_mape, 6)
                    || '; horizon_months=' || p_horizon_months,
                'Forecast model evaluated and future values stored.'
            );
        END save_method_forecasts;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'ANALYST');
        SAVEPOINT before_forecast_comparison;

        IF TRIM(p_station_code) IS NULL
           OR p_horizon_months IS NULL
           OR p_horizon_months < 1
           OR p_horizon_months > 12 THEN
            RAISE_APPLICATION_ERROR(
                -20074,
                'Provide a station code and forecast horizon from 1 to 12 months.'
            );
        END IF;

        SELECT station_id
        INTO l_station_id
        FROM STATIONS
        WHERE station_code = TRIM(p_station_code)
          AND is_active = 'Y';

        FOR month_record IN c_monthly(l_station_id) LOOP
            l_month_count := l_month_count + 1;
            l_months(l_month_count) := month_record.month_start;
            l_levels(l_month_count) := month_record.average_level_m;
        END LOOP;

        IF l_month_count < 24 THEN
            RAISE_APPLICATION_ERROR(
                -20075,
                'At least 24 telemetry months are required for forecast comparison.'
            );
        END IF;

        SELECT method_id
        INTO l_seasonal_method_id
        FROM FORECAST_METHODS
        WHERE method_code = 'SEASONAL_AVERAGE'
          AND is_active = 'Y';

        SELECT method_id
        INTO l_linear_method_id
        FROM FORECAST_METHODS
        WHERE method_code = 'LINEAR_TREND'
          AND is_active = 'Y';

        l_validation_start := GREATEST(13, l_month_count - 11);
        l_validation_count := l_month_count - l_validation_start + 1;
        l_holdout_count := 0;

        FOR i IN l_validation_start .. l_month_count LOOP
            l_seasonal_prediction :=
                seasonal_prediction(l_months(i), i - 1);
            l_linear_prediction :=
                linear_prediction(l_months(i), i - 1);

            l_seasonal_abs_sum :=
                l_seasonal_abs_sum + ABS(l_levels(i) - l_seasonal_prediction);
            l_seasonal_sq_sum :=
                l_seasonal_sq_sum + POWER(l_levels(i) - l_seasonal_prediction, 2);

            l_linear_abs_sum :=
                l_linear_abs_sum + ABS(l_levels(i) - l_linear_prediction);
            l_linear_sq_sum :=
                l_linear_sq_sum + POWER(l_levels(i) - l_linear_prediction, 2);

            IF l_levels(i) <> 0 THEN
                l_seasonal_pct_sum :=
                    l_seasonal_pct_sum
                    + 100 * ABS(l_levels(i) - l_seasonal_prediction)
                    / ABS(l_levels(i));
                l_seasonal_pct_count := l_seasonal_pct_count + 1;

                l_linear_pct_sum :=
                    l_linear_pct_sum
                    + 100 * ABS(l_levels(i) - l_linear_prediction)
                    / ABS(l_levels(i));
                l_linear_pct_count := l_linear_pct_count + 1;
            END IF;

            l_holdout_count := l_holdout_count + 1;
        END LOOP;

        l_seasonal_mae := l_seasonal_abs_sum / l_holdout_count;
        l_seasonal_rmse := SQRT(l_seasonal_sq_sum / l_holdout_count);
        l_seasonal_mape :=
            CASE
                WHEN l_seasonal_pct_count > 0
                THEN l_seasonal_pct_sum / l_seasonal_pct_count
            END;

        l_linear_mae := l_linear_abs_sum / l_holdout_count;
        l_linear_rmse := SQRT(l_linear_sq_sum / l_holdout_count);
        l_linear_mape :=
            CASE
                WHEN l_linear_pct_count > 0
                THEN l_linear_pct_sum / l_linear_pct_count
            END;

        save_method_forecasts(
            l_seasonal_method_id,
            'SEASONAL_AVERAGE',
            l_seasonal_mae,
            l_seasonal_rmse,
            l_seasonal_mape
        );

        save_method_forecasts(
            l_linear_method_id,
            'LINEAR_TREND',
            l_linear_mae,
            l_linear_rmse,
            l_linear_mape
        );

        DBMS_OUTPUT.PUT_LINE(
            'Forecast comparison complete for station '
            || TRIM(p_station_code)
            || ' using ' || l_validation_count
            || ' walk-forward validation months.'
        );
        DBMS_OUTPUT.PUT_LINE(
            'Seasonal average: MAE=' || ROUND(l_seasonal_mae, 4)
            || ', RMSE=' || ROUND(l_seasonal_rmse, 4)
            || ', MAPE=' || ROUND(l_seasonal_mape, 2) || '%'
        );
        DBMS_OUTPUT.PUT_LINE(
            'Linear trend: MAE=' || ROUND(l_linear_mae, 4)
            || ', RMSE=' || ROUND(l_linear_rmse, 4)
            || ', MAPE=' || ROUND(l_linear_mape, 2) || '%'
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            ROLLBACK TO before_forecast_comparison;
            RAISE_APPLICATION_ERROR(
                -20076,
                'No active station or required forecast method is configured.'
            );
        WHEN OTHERS THEN
            ROLLBACK TO before_forecast_comparison;
            RAISE;
    END run_comparison;
END PKG_FORECASTING;
/
