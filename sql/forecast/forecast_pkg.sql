-- forecast: expected attendance next month per district, by two methods.
--   LINEAR  least-squares line through every earlier month's rate
--   MA3     average of the last three months
-- Each is backtested by predicting every month from the months before it
-- (walk-forward); the method with the lower mean absolute error in a district
-- is the one used there. Districts forecast under 70% get a FORECAST_LOW alert.

CREATE TABLE forecast_backtest (
  district_id NUMBER NOT NULL REFERENCES district,
  month       DATE NOT NULL,
  actual_rate NUMBER NOT NULL,
  linear_rate NUMBER NOT NULL,
  ma3_rate    NUMBER NOT NULL,
  CONSTRAINT forecast_backtest_pk PRIMARY KEY (district_id, month)
);

CREATE TABLE attendance_forecast (
  district_id        NUMBER NOT NULL REFERENCES district,
  forecast_month     DATE NOT NULL,
  months_of_history  NUMBER NOT NULL,
  linear_rate        NUMBER NOT NULL,
  ma3_rate           NUMBER NOT NULL,
  linear_mae         NUMBER,
  ma3_mae            NUMBER,
  chosen_method      VARCHAR2(10) NOT NULL CONSTRAINT forecast_method_ck CHECK (chosen_method IN ('LINEAR', 'MA3')),
  chosen_rate        NUMBER NOT NULL CONSTRAINT forecast_rate_ck CHECK (chosen_rate BETWEEN 0 AND 1),
  active_residents   NUMBER NOT NULL,
  expected_attendees NUMBER NOT NULL,
  computed_at        TIMESTAMP WITH TIME ZONE NOT NULL,
  CONSTRAINT attendance_forecast_pk PRIMARY KEY (district_id, forecast_month),
  CONSTRAINT forecast_attendees_ck CHECK (expected_attendees BETWEEN 0 AND active_residents)
);

CREATE OR REPLACE PACKAGE forecast_pkg AS
  c_warn_below CONSTANT NUMBER := 0.70;

  -- Rate predicted for the month after p_rates(p_upto), from p_rates(1..p_upto).
  FUNCTION predict_linear(p_rates SYS.ODCINUMBERLIST, p_upto PLS_INTEGER) RETURN NUMBER;
  FUNCTION predict_ma3(p_rates SYS.ODCINUMBERLIST, p_upto PLS_INTEGER) RETURN NUMBER;

  -- Rebuilds the backtest and the forecasts; admin or officer. Returns the
  -- number of districts flagged.
  FUNCTION refresh(p_actor_id NUMBER) RETURN NUMBER;
END forecast_pkg;
/

CREATE OR REPLACE PACKAGE BODY forecast_pkg AS
  FUNCTION clamp(x NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN LEAST(1, GREATEST(0, x));
  END;

  FUNCTION predict_linear(p_rates SYS.ODCINUMBERLIST, p_upto PLS_INTEGER) RETURN NUMBER IS
    sx NUMBER := 0; sy NUMBER := 0; sxx NUMBER := 0; sxy NUMBER := 0; n NUMBER := p_upto;
    slope NUMBER;
  BEGIN
    IF n < 2 THEN
      RETURN clamp(p_rates(n));
    END IF;
    FOR i IN 1 .. n LOOP
      sx := sx + i; sy := sy + p_rates(i); sxx := sxx + i * i; sxy := sxy + i * p_rates(i);
    END LOOP;
    slope := (n * sxy - sx * sy) / (n * sxx - sx * sx);
    RETURN clamp((sy - slope * sx) / n + slope * (n + 1));
  END;

  FUNCTION predict_ma3(p_rates SYS.ODCINUMBERLIST, p_upto PLS_INTEGER) RETURN NUMBER IS
    s NUMBER := 0; k PLS_INTEGER := 0;
  BEGIN
    FOR i IN GREATEST(1, p_upto - 2) .. p_upto LOOP
      s := s + p_rates(i); k := k + 1;
    END LOOP;
    RETURN clamp(s / k);
  END;

  FUNCTION refresh(p_actor_id NUMBER) RETURN NUMBER IS
    v_actor sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'ADMIN,AREA_OFFICER', 'REFRESH_FORECAST');
    TYPE t_dates IS TABLE OF DATE;
    TYPE t_bt IS TABLE OF forecast_backtest%ROWTYPE;
    TYPE t_fc IS TABLE OF attendance_forecast%ROWTYPE;
    v_rates  SYS.ODCINUMBERLIST;
    v_months t_dates;
    v_bt     t_bt := t_bt();
    v_fc     t_fc := t_fc();
    v_lin_err NUMBER; v_ma_err NUMBER; v_n NUMBER;
    v_active NUMBER;
    v_flagged NUMBER := 0;
  BEGIN
    DELETE FROM forecast_backtest;
    DELETE FROM attendance_forecast;
    -- A new forecast replaces the old warnings rather than repeating them.
    UPDATE alert SET status = 'SEEN' WHERE kind = 'FORECAST_LOW' AND status = 'OPEN';

    FOR d IN (SELECT DISTINCT district_id, district FROM v_attendance_rate WHERE area_level = 'DISTRICT') LOOP
      SELECT attended / expected, month BULK COLLECT INTO v_rates, v_months
        FROM v_attendance_rate
       WHERE area_level = 'DISTRICT' AND district_id = d.district_id AND expected > 0
       ORDER BY month;
      CONTINUE WHEN v_rates.COUNT = 0;

      -- Walk forward from the 4th month: each month predicted from those before it.
      v_lin_err := 0; v_ma_err := 0; v_n := 0;
      FOR t IN 4 .. v_rates.COUNT LOOP
        v_bt.EXTEND;
        v_bt(v_bt.COUNT).district_id := d.district_id;
        v_bt(v_bt.COUNT).month := v_months(t);
        v_bt(v_bt.COUNT).actual_rate := v_rates(t);
        v_bt(v_bt.COUNT).linear_rate := predict_linear(v_rates, t - 1);
        v_bt(v_bt.COUNT).ma3_rate := predict_ma3(v_rates, t - 1);
        v_lin_err := v_lin_err + ABS(v_bt(v_bt.COUNT).linear_rate - v_rates(t));
        v_ma_err := v_ma_err + ABS(v_bt(v_bt.COUNT).ma3_rate - v_rates(t));
        v_n := v_n + 1;
      END LOOP;

      SELECT COUNT(*) INTO v_active FROM resident r JOIN v_village_geo g ON g.village_id = r.village_id
       WHERE g.district_id = d.district_id AND r.is_active = 'Y'
         AND EXISTS (SELECT 1 FROM umuganda_session s WHERE s.village_id = r.village_id);

      v_fc.EXTEND;
      v_fc(v_fc.COUNT).district_id := d.district_id;
      v_fc(v_fc.COUNT).forecast_month := ADD_MONTHS(v_months(v_months.COUNT), 1);
      v_fc(v_fc.COUNT).months_of_history := v_rates.COUNT;
      v_fc(v_fc.COUNT).linear_rate := predict_linear(v_rates, v_rates.COUNT);
      v_fc(v_fc.COUNT).ma3_rate := predict_ma3(v_rates, v_rates.COUNT);
      v_fc(v_fc.COUNT).linear_mae := CASE WHEN v_n > 0 THEN v_lin_err / v_n END;
      v_fc(v_fc.COUNT).ma3_mae := CASE WHEN v_n > 0 THEN v_ma_err / v_n END;
      -- Without a backtest the steadier moving average is used.
      v_fc(v_fc.COUNT).chosen_method := CASE WHEN v_n > 0 AND v_lin_err < v_ma_err THEN 'LINEAR' ELSE 'MA3' END;
      v_fc(v_fc.COUNT).chosen_rate := CASE v_fc(v_fc.COUNT).chosen_method
                                        WHEN 'LINEAR' THEN v_fc(v_fc.COUNT).linear_rate ELSE v_fc(v_fc.COUNT).ma3_rate END;
      v_fc(v_fc.COUNT).active_residents := v_active;
      v_fc(v_fc.COUNT).expected_attendees := ROUND(v_active * v_fc(v_fc.COUNT).chosen_rate);
      v_fc(v_fc.COUNT).computed_at := clock_pkg.now;

      IF v_fc(v_fc.COUNT).chosen_rate < c_warn_below THEN
        v_flagged := v_flagged + 1;
        alert_pkg.raise_alert('FORECAST_LOW',
          d.district || ': about ' || ROUND(100 * v_fc(v_fc.COUNT).chosen_rate) || '% attendance expected in '
          || TO_CHAR(v_fc(v_fc.COUNT).forecast_month, 'Mon YYYY') || ' (' || v_fc(v_fc.COUNT).chosen_method
          || '), below the ' || ROUND(100 * c_warn_below) || '% mark.', p_district_id => d.district_id);
      END IF;
    END LOOP;

    FORALL i IN 1 .. v_bt.COUNT INSERT INTO forecast_backtest VALUES v_bt(i);
    FORALL i IN 1 .. v_fc.COUNT INSERT INTO attendance_forecast VALUES v_fc(i);
    audit_pkg.ok(v_actor.user_id, 'REFRESH_FORECAST', NULL, v_fc.COUNT || ' districts, ' || v_flagged || ' flagged');
    RETURN v_flagged;
  END;
END forecast_pkg;
/

CREATE OR REPLACE FUNCTION forecast_pkg_warn RETURN NUMBER DETERMINISTIC IS
BEGIN
  RETURN forecast_pkg.c_warn_below;
END;
/

-- Q6 as people read it: both methods side by side, the one used, and the warning.
CREATE OR REPLACE VIEW v_forecast AS
SELECT d.name AS district, f.forecast_month, f.months_of_history,
       ROUND(100 * f.linear_rate, 1) AS linear_pct, ROUND(100 * f.ma3_rate, 1) AS ma3_pct,
       ROUND(100 * f.linear_mae, 2) AS linear_mae_pts, ROUND(100 * f.ma3_mae, 2) AS ma3_mae_pts,
       f.chosen_method, ROUND(100 * f.chosen_rate, 1) AS forecast_pct,
       f.active_residents, f.expected_attendees,
       CASE WHEN f.chosen_rate < forecast_pkg_warn() THEN 'LOW' ELSE 'OK' END AS warning
  FROM attendance_forecast f JOIN district d ON d.district_id = f.district_id;
