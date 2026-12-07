import os
from datetime import date, datetime, time, timedelta
from pathlib import Path

import oracledb
import pandas as pd
import streamlit as st
from dotenv import load_dotenv

from scripts import ask_system


PROJECT_DIR = Path(__file__).resolve().parent
load_dotenv(PROJECT_DIR / ".env")

DB_USER = os.getenv("ORACLE_USER")
DB_PASSWORD = os.getenv("ORACLE_PASSWORD")
DB_DSN = os.getenv("ORACLE_DSN")
STATION_CODE = "294702"
ALL_ROLES = ("ADMIN", "ANALYST", "OPERATOR", "VIEWER")

PAGE_ROLES = {
    "Dashboard": ALL_ROLES,
    "Water Monitoring": ALL_ROLES,
    "Historical & Seasonal Analysis": ALL_ROLES,
    "Forecasting": ("ADMIN", "ANALYST", "VIEWER"),
    "Risk Alerts": ALL_ROLES,
    "Data Management": ALL_ROLES,
    "Users & Audit": ("ADMIN",),
    "Ask Your System": ALL_ROLES,
}

AI_SOURCE_VIEWS = {
    "current_conditions": "V_WATER_LEVEL_OBSERVATIONS",
    "period_summary": "V_WATER_LEVEL_OBSERVATIONS",
    "year_summary": "V_YEARLY_WATER_LEVELS",
    "year_range_comparison": "V_YEARLY_WATER_LEVELS",
    "year_pair_comparison": "V_YEARLY_WATER_LEVELS",
    "year_range_summary": "V_YEARLY_WATER_LEVELS",
    "historical_extreme": "V_WATER_LEVEL_OBSERVATIONS",
    "overview": "V_MONTHLY_WATER_LEVELS",
    "monthly_trend": "V_MONTHLY_WATER_LEVELS",
    "highest_months": "V_MONTHLY_WATER_LEVELS",
    "seasonal_patterns": "V_MONTHLY_WATER_LEVELS",
    "import_quality": "V_IMPORT_QUALITY",
    "rejection_reasons": "V_REJECTED_RECORD_DETAILS",
    "rejected_records": "V_REJECTED_RECORD_DETAILS",
    "latest_import": "V_IMPORT_QUALITY",
    "monitoring_gaps": "V_TELEMETRY_STAGED_TIMESTAMPS",
    "risk_status": "V_ACTIVE_RISK_THRESHOLDS",
    "threshold_periods": (
        "V_WATER_LEVEL_OBSERVATIONS, V_ACTIVE_RISK_THRESHOLDS"
    ),
    "alert_summary": "V_RISK_ALERT_HISTORY",
    "forecast_threshold_check": "V_FORECAST_VALUES",
    "operations_brief": (
        "V_WATER_LEVEL_OBSERVATIONS, V_ACTIVE_RISK_THRESHOLDS, "
        "V_RISK_ALERT_HISTORY, V_IMPORT_QUALITY, V_FORECAST_VALUES"
    ),
    "forecast_comparison": "V_FORECAST_COMPARISON",
    "forecast_values": "V_FORECAST_VALUES",
    "open_alerts": "V_OPEN_RISK_ALERTS",
    "alert_history": "V_RISK_ALERT_HISTORY",
}


@st.cache_resource
def get_pool():
    if not all((DB_USER, DB_PASSWORD, DB_DSN)):
        raise ValueError("Set ORACLE_USER, ORACLE_PASSWORD and ORACLE_DSN in .env.")

    return oracledb.create_pool(
        user=DB_USER,
        password=DB_PASSWORD,
        dsn=DB_DSN,
        min=1,
        max=8,
        increment=1,
        getmode=oracledb.POOL_GETMODE_WAIT,
        wait_timeout=10_000,
        timeout=60,
    )


def has_page_access(page, role):
    return role in PAGE_ROLES.get(page, ())


def dataframe_from_rows(rows):
    return pd.DataFrame.from_records(rows) if rows else pd.DataFrame()


def query_rows(sql, binds=None, roles=ALL_ROLES):
    connection = st.session_state.get("db_connection")
    if connection is None:
        raise RuntimeError("Sign in before querying project data.")

    cursor = connection.cursor()
    try:
        cursor.callproc("PKG_SECURITY.REQUIRE_ANY_ROLE", list(roles))
        cursor.execute(sql, binds or {})
        columns = [column[0].lower() for column in cursor.description]
        return [dict(zip(columns, row)) for row in cursor.fetchall()]
    finally:
        cursor.close()


def call_action(package_procedure, arguments, roles):
    connection = st.session_state.get("db_connection")
    if connection is None:
        raise RuntimeError("Sign in before changing project data.")

    cursor = connection.cursor()
    try:
        cursor.callproc("PKG_SECURITY.REQUIRE_ANY_ROLE", list(roles))
        cursor.callproc(package_procedure, arguments)
        connection.commit()
    except oracledb.Error:
        connection.rollback()
        raise
    finally:
        cursor.close()


def date_range_values(value):
    if isinstance(value, tuple) and len(value) == 2:
        return value[0], value[1]
    if isinstance(value, date):
        return value, value
    return None, None


def export_button(rows, label, file_name, key):
    if not rows:
        return
    csv_bytes = dataframe_from_rows(rows).to_csv(index=False).encode("utf-8")
    st.download_button(
        label,
        data=csv_bytes,
        file_name=file_name,
        mime="text/csv",
        key=key,
    )


def login():
    st.caption("Sign in with your application account.")
    with st.form("login_form", clear_on_submit=True):
        username = st.text_input("Username")
        password = st.text_input("Password", type="password")
        submitted = st.form_submit_button("Sign in", type="primary")

    if not submitted:
        return
    if not username.strip() or not password:
        st.error("Enter both username and password.")
        return

    connection = None
    cursor = None
    try:
        connection = get_pool().acquire()
        cursor = connection.cursor()
        user_id = cursor.callfunc(
            "PKG_SECURITY.LOGIN",
            oracledb.NUMBER,
            [username.strip(), password],
        )
        cursor.execute(
            """
            SELECT u.username, r.role_name
            FROM APP_USERS u
            JOIN APP_ROLES r ON r.role_id = u.role_id
            WHERE u.user_id = :user_id
              AND u.account_status = 'ACTIVE'
            """,
            user_id=user_id,
        )
        identity = cursor.fetchone()
        if identity is None:
            raise RuntimeError("The signed-in account is not active.")

        connection.commit()
        st.session_state["db_connection"] = connection
        st.session_state["username"] = identity[0]
        st.session_state["role"] = identity[1]
        st.session_state["user_id"] = user_id
        st.rerun()
    except oracledb.Error as error:
        if connection is not None:
            connection.rollback()
        st.error(f"Sign-in failed: {error}")
    except RuntimeError as error:
        if connection is not None:
            connection.rollback()
        st.error(str(error))
    finally:
        if cursor is not None:
            cursor.close()
        if (
            connection is not None
            and st.session_state.get("db_connection") is not connection
        ):
            connection.close()


def logout():
    connection = st.session_state.get("db_connection")
    if connection is not None:
        cursor = connection.cursor()
        try:
            cursor.callproc("PKG_SECURITY.LOGOUT")
            connection.commit()
        except oracledb.Error as error:
            connection.rollback()
            st.error(f"Logout audit could not be recorded: {error}")
        finally:
            cursor.close()
            connection.close()

    for key in ("db_connection", "username", "role", "user_id"):
        st.session_state.pop(key, None)


def show_dashboard():
    st.header("Dashboard")
    latest = query_rows(
        """
        SELECT observed_at, water_level_m
        FROM V_CURRENT_WATER_LEVEL
        WHERE station_code = :station_code
        """,
        {"station_code": STATION_CODE},
    )
    totals = query_rows(
        """
        SELECT COUNT(*) AS reading_count,
               ROUND(AVG(water_level_m), 4) AS average_level_m,
               MIN(water_level_m) AS minimum_level_m,
               MAX(water_level_m) AS maximum_level_m
        FROM V_WATER_LEVEL_OBSERVATIONS
        WHERE station_code = :station_code
          AND source_type = 'TELEMETRY'
        """,
        {"station_code": STATION_CODE},
    )[0]
    active_alerts = query_rows(
        """
        SELECT COUNT(*) AS alert_count
        FROM V_RISK_ALERT_HISTORY
        WHERE station_code = :station_code
          AND alert_status IN ('OPEN', 'ACKNOWLEDGED')
        """,
        {"station_code": STATION_CODE},
    )[0]["alert_count"]

    metrics = st.columns(6)
    latest_level = latest[0]["water_level_m"] if latest else None
    metrics[0].metric(
        "Latest stored level",
        f"{latest_level:.4f} m" if latest_level is not None else "Unavailable",
        help=(
            f"Observed at {latest[0]['observed_at']} UTC"
            if latest
            else "No telemetry observation is stored."
        ),
    )
    metrics[1].metric("Telemetry readings", f"{totals['reading_count']:,}")
    metrics[2].metric(
        "Mean level",
        f"{totals['average_level_m']:.4f} m"
        if totals["average_level_m"] is not None
        else "Unavailable",
    )
    metrics[3].metric(
        "Maximum level",
        f"{totals['maximum_level_m']:.4f} m"
        if totals["maximum_level_m"] is not None
        else "Unavailable",
    )
    metrics[4].metric(
        "Minimum level",
        f"{totals['minimum_level_m']:.4f} m"
        if totals["minimum_level_m"] is not None
        else "Unavailable",
    )
    metrics[5].metric("Unresolved alerts", f"{active_alerts:,}")

    trend = query_rows(
        """
        SELECT month_start, average_level_m, reading_count
        FROM V_MONTHLY_WATER_LEVELS
        WHERE station_code = :station_code
          AND source_type = 'TELEMETRY'
        ORDER BY month_start
        """,
        {"station_code": STATION_CODE},
    )
    st.subheader("Telemetry trend")
    if trend:
        chart = dataframe_from_rows(trend).set_index("month_start")
        st.line_chart(chart["average_level_m"])
    else:
        st.info("No monthly telemetry trend is available.")

    recent = query_rows(
        """
        SELECT observed_at, water_level_m
        FROM V_WATER_LEVEL_OBSERVATIONS
        WHERE station_code = :station_code
          AND source_type = 'TELEMETRY'
        ORDER BY observed_at DESC
        FETCH FIRST 20 ROWS ONLY
        """,
        {"station_code": STATION_CODE},
    )
    st.subheader("Recent readings")
    st.dataframe(dataframe_from_rows(recent), hide_index=True, use_container_width=True)

    forecasts = query_rows(
        """
        WITH latest_runs AS (
            SELECT method_code, MAX(run_created_at) run_created_at
            FROM V_FORECAST_VALUES
            WHERE station_code = :station_code
            GROUP BY method_code
        )
        SELECT f.method_name, f.target_at, f.predicted_level_m,
               f.lower_bound_m, f.upper_bound_m,
               f.run_created_at, f.training_end
        FROM V_FORECAST_VALUES f
        JOIN latest_runs l
          ON l.method_code = f.method_code
         AND l.run_created_at = f.run_created_at
        WHERE f.station_code = :station_code
        ORDER BY f.target_at, f.method_name
        """,
        {"station_code": STATION_CODE},
    )
    st.subheader("Latest saved forecast")
    if forecasts:
        st.caption(
            "Stored database predictions only. Check the training-data date; "
            "these are not live sensor readings."
        )
        st.dataframe(
            dataframe_from_rows(forecasts),
            hide_index=True,
            use_container_width=True,
        )
    else:
        st.info("No saved forecasts are available.")


def show_water_monitoring():
    st.header("Water Monitoring")
    source_choice = st.selectbox(
        "Data source",
        ("TELEMETRY", "OBSERVERS", "HISTORICAL"),
        key="monitoring_source",
    )
    latest = query_rows(
        """
        SELECT MAX(observed_at) latest_observation
        FROM V_WATER_LEVEL_OBSERVATIONS
        WHERE station_code = :station_code
          AND source_type = 'TELEMETRY'
        """,
        {"station_code": STATION_CODE},
    )[0]["latest_observation"]
    default_end = latest.date() if latest is not None else date.today()
    default_start = default_end - timedelta(days=30)
    selected_range = st.date_input(
        "Observation date range",
        value=(default_start, default_end),
        key="monitoring_dates",
    )
    start_date, end_date = date_range_values(selected_range)
    if start_date is None or end_date is None:
        st.info("Select a start and end date.")
        return
    if end_date < start_date:
        st.error("The end date must not precede the start date.")
        return

    rows = query_rows(
        """
        SELECT o.observed_at, o.water_level_m, o.source_type,
               t.low_critical_m, t.low_warning_m,
               t.high_warning_m, t.high_critical_m,
               CASE
                   WHEN o.source_type <> 'TELEMETRY'
                       THEN 'Threshold bands are telemetry-only'
                   WHEN t.low_critical_m IS NOT NULL
                    AND o.water_level_m <= t.low_critical_m
                       THEN 'LOW CRITICAL'
                   WHEN t.low_warning_m IS NOT NULL
                    AND o.water_level_m <= t.low_warning_m
                       THEN 'LOW WARNING'
                   WHEN t.high_critical_m IS NOT NULL
                    AND o.water_level_m >= t.high_critical_m
                       THEN 'HIGH CRITICAL'
                   WHEN t.high_warning_m IS NOT NULL
                    AND o.water_level_m >= t.high_warning_m
                       THEN 'HIGH WARNING'
                   ELSE 'Within configured bands'
               END AS threshold_context
        FROM V_WATER_LEVEL_OBSERVATIONS o
        LEFT JOIN V_ACTIVE_RISK_THRESHOLDS t
          ON t.station_code = o.station_code
         AND o.source_type = 'TELEMETRY'
        WHERE o.station_code = :station_code
          AND o.source_type = :source_type
          AND o.observed_at >= :start_at
          AND o.observed_at < :end_at
        ORDER BY o.observed_at
        FETCH FIRST 5000 ROWS ONLY
        """,
        {
            "station_code": STATION_CODE,
            "source_type": source_choice,
            "start_at": datetime.combine(start_date, time.min),
            "end_at": datetime.combine(end_date + timedelta(days=1), time.min),
        },
    )
    st.caption(
        "Threshold bands are statistical anomaly indicators, not engineering "
        "or power-generation limits. At most 5,000 readings are displayed."
    )
    if rows:
        frame = dataframe_from_rows(rows)
        chart_columns = [
            "water_level_m",
            "low_critical_m",
            "low_warning_m",
            "high_warning_m",
            "high_critical_m",
        ]
        st.line_chart(frame.set_index("observed_at")[chart_columns])
        st.dataframe(frame, hide_index=True, use_container_width=True)
        violations = frame["threshold_context"].value_counts()
        if len(violations):
            st.bar_chart(violations)
        export_button(rows, "Download readings CSV", "water-readings.csv", "monitoring_export")
    else:
        st.info("No observations were recorded in the selected date range.")


def show_historical_analysis():
    st.header("Historical & Seasonal Analysis")
    sources = query_rows(
        "SELECT source_type FROM DATA_SOURCES ORDER BY source_type"
    )
    source_options = ["All sources"] + [row["source_type"] for row in sources]
    source_choice = st.selectbox("Dataset source", source_options)

    selected_range = st.date_input(
        "Historical date range",
        value=(date(1974, 1, 1), date.today()),
        key="historical_dates",
    )
    start_date, end_date = date_range_values(selected_range)
    if start_date is None or end_date is None or end_date < start_date:
        st.info("Choose a valid start and end date.")
        return

    source_filter = None if source_choice == "All sources" else source_choice
    binds = {
        "station_code": STATION_CODE,
        "source_type": source_filter,
        "start_at": datetime.combine(start_date, time.min),
        "end_at": datetime.combine(end_date + timedelta(days=1), time.min),
    }
    yearly = query_rows(
        """
        SELECT source_type, calendar_year, reading_count, average_level_m,
               minimum_level_m, maximum_level_m
        FROM V_YEARLY_WATER_LEVELS
        WHERE station_code = :station_code
          AND (:source_type IS NULL OR source_type = :source_type)
          AND calendar_year BETWEEN EXTRACT(YEAR FROM :start_at)
                                AND EXTRACT(YEAR FROM :end_at)
        ORDER BY calendar_year, source_type
        """,
        binds,
    )
    historical = query_rows(
        """
        SELECT observed_at, water_level_m, source_type
        FROM V_WATER_LEVEL_OBSERVATIONS
        WHERE station_code = :station_code
          AND (:source_type IS NULL OR source_type = :source_type)
          AND observed_at >= :start_at
          AND observed_at < :end_at
        ORDER BY observed_at
        FETCH FIRST 5000 ROWS ONLY
        """,
        binds,
    )
    st.subheader("Yearly summary")
    st.dataframe(dataframe_from_rows(yearly), hide_index=True, use_container_width=True)
    export_button(yearly, "Download yearly summary", "yearly-summary.csv", "yearly_export")

    extremes = query_rows(
        """
        SELECT source_type, reading_count, first_observation, last_observation,
               maximum_level_m, maximum_observed_at,
               minimum_level_m, minimum_observed_at
        FROM V_HISTORICAL_EXTREMES
        WHERE station_code = :station_code
          AND (:source_type IS NULL OR source_type = :source_type)
        ORDER BY source_type
        """,
        {"station_code": STATION_CODE, "source_type": source_filter},
    )
    st.subheader("Recorded historical extremes")
    st.dataframe(
        dataframe_from_rows(extremes),
        hide_index=True,
        use_container_width=True,
    )

    st.subheader("Measurements in the selected period")
    if historical:
        frame = dataframe_from_rows(historical)
        st.line_chart(frame.set_index("observed_at")["water_level_m"])
        st.dataframe(frame, hide_index=True, use_container_width=True)
        export_button(
            historical,
            "Download measurements",
            "historical-measurements.csv",
            "historical_export",
        )
        if len(historical) == 5000:
            st.warning("The measurement table is limited to the first 5,000 matching rows.")
    else:
        st.info("No measurements exist in this date range for the selected source.")

    st.subheader("Calendar-month patterns")
    seasonal = query_rows(
        """
        SELECT calendar_month, average_level_m, months_observed,
               monthly_average_stddev_m
        FROM V_SEASONAL_WATER_LEVELS
        WHERE station_code = :station_code
          AND (:source_type IS NULL OR source_type = :source_type)
        ORDER BY calendar_month
        """,
        {"station_code": STATION_CODE, "source_type": source_filter},
    )
    if seasonal:
        seasonal_frame = dataframe_from_rows(seasonal)
        st.bar_chart(seasonal_frame.set_index("calendar_month")["average_level_m"])
        st.dataframe(seasonal_frame, hide_index=True, use_container_width=True)

    unusual = query_rows(
        """
        WITH monthly AS (
            SELECT EXTRACT(YEAR FROM month_start) calendar_year,
                   EXTRACT(MONTH FROM month_start) calendar_month,
                   source_type, average_level_m
            FROM V_MONTHLY_WATER_LEVELS
            WHERE station_code = :station_code
              AND (:source_type IS NULL OR source_type = :source_type)
        ),
        normals AS (
            SELECT source_type, calendar_month,
                   AVG(average_level_m) normal_level_m
            FROM monthly
            GROUP BY source_type, calendar_month
        )
        SELECT m.source_type, m.calendar_year, m.calendar_month,
               ROUND(m.average_level_m, 4) observed_monthly_average_m,
               ROUND(n.normal_level_m, 4) calendar_month_normal_m,
               ROUND(m.average_level_m - n.normal_level_m, 4) deviation_m
        FROM monthly m
        JOIN normals n
          ON n.source_type = m.source_type
         AND n.calendar_month = m.calendar_month
        ORDER BY ABS(m.average_level_m - n.normal_level_m) DESC
        FETCH FIRST 20 ROWS ONLY
        """,
        {"station_code": STATION_CODE, "source_type": source_filter},
    )
    st.subheader("Largest departures from calendar-month averages")
    st.caption(
        "These are descriptive departures from each calendar month's historical "
        "mean, not formal anomaly or drought classifications."
    )
    st.dataframe(dataframe_from_rows(unusual), hide_index=True, use_container_width=True)

    st.subheader("2004-2008 drought-period data check")
    drought_years = query_rows(
        """
        SELECT calendar_year, SUM(reading_count) reading_count,
               ROUND(
                   SUM(average_level_m * reading_count) / SUM(reading_count),
                   4
               ) average_level_m
        FROM V_YEARLY_WATER_LEVELS
        WHERE station_code = :station_code
          AND calendar_year BETWEEN 2004 AND 2008
          AND (:source_type IS NULL OR source_type = :source_type)
        GROUP BY calendar_year
        ORDER BY calendar_year
        """,
        {"station_code": STATION_CODE, "source_type": source_filter},
    )
    if drought_years:
        st.dataframe(
            dataframe_from_rows(drought_years),
            hide_index=True,
            use_container_width=True,
        )
    else:
        st.info(
            "There are no accepted readings from 2004-2008 for the selected "
            "source, so a drought-period comparison cannot be calculated."
        )


def show_forecasting():
    st.header("Forecasting")
    comparisons = query_rows(
        """
        SELECT run_id, method_code, method_name, training_start, training_end,
               training_records, mae, rmse, mape, created_at
        FROM V_FORECAST_COMPARISON
        WHERE station_code = :station_code
        ORDER BY created_at DESC, method_name
        """,
        {"station_code": STATION_CODE},
    )
    st.subheader("Forecast method history and backtest accuracy")
    st.dataframe(
        dataframe_from_rows(comparisons),
        hide_index=True,
        use_container_width=True,
    )
    comparable_scores = [
        row for row in comparisons if row["rmse"] is not None
    ]
    if comparable_scores:
        best_method = min(comparable_scores, key=lambda row: row["rmse"])
        st.info(
            f"Among the stored runs, {best_method['method_name']} has the lowest "
            f"RMSE ({best_method['rmse']} m). This identifies the better result "
            "for this backtest, not a guarantee of future accuracy."
        )
    export_button(
        comparisons,
        "Download forecast comparison",
        "forecast-comparison.csv",
        "forecast_comparison_export",
    )

    forecasts = query_rows(
        """
        WITH latest_runs AS (
            SELECT method_code, MAX(run_created_at) run_created_at
            FROM V_FORECAST_VALUES
            WHERE station_code = :station_code
            GROUP BY method_code
        )
        SELECT f.method_name, f.target_at, f.predicted_level_m,
               f.lower_bound_m, f.upper_bound_m, f.confidence_level,
               f.training_end, f.run_created_at
        FROM V_FORECAST_VALUES f
        JOIN latest_runs l
          ON l.method_code = f.method_code
         AND l.run_created_at = f.run_created_at
        WHERE f.station_code = :station_code
        ORDER BY f.target_at, f.method_name
        """,
        {"station_code": STATION_CODE},
    )
    st.subheader("Latest stored predictions")
    st.caption(
        "Predictions and intervals are stored by the database forecasting package. "
        "The AI and this page do not create daily predictions."
    )
    if forecasts:
        forecast_frame = dataframe_from_rows(forecasts)
        st.line_chart(
            forecast_frame.pivot(
                index="target_at",
                columns="method_name",
                values="predicted_level_m",
            )
        )
        st.subheader("Prediction interval bounds")
        interval_frame = forecast_frame.melt(
            id_vars=["target_at", "method_name"],
            value_vars=["lower_bound_m", "predicted_level_m", "upper_bound_m"],
            var_name="measure",
            value_name="water_level_m",
        )
        interval_frame["series"] = (
            interval_frame["method_name"] + " - " + interval_frame["measure"]
        )
        st.line_chart(
            interval_frame.pivot(
                index="target_at",
                columns="series",
                values="water_level_m",
            )
        )
        st.dataframe(forecast_frame, hide_index=True, use_container_width=True)
        export_button(
            forecasts,
            "Download saved forecast values",
            "forecast-values.csv",
            "forecast_values_export",
        )

    actual_vs_predicted = query_rows(
        """
        WITH latest_runs AS (
            SELECT method_code, MAX(run_created_at) run_created_at
            FROM V_FORECAST_VALUES
            WHERE station_code = :station_code
            GROUP BY method_code
        )
        SELECT f.method_name, f.target_at, m.average_level_m actual_level_m,
               f.predicted_level_m, f.lower_bound_m, f.upper_bound_m
        FROM V_FORECAST_VALUES f
        JOIN latest_runs l
          ON l.method_code = f.method_code
         AND l.run_created_at = f.run_created_at
        LEFT JOIN V_MONTHLY_WATER_LEVELS m
          ON m.station_code = f.station_code
         AND m.source_type = 'TELEMETRY'
         AND m.month_start = TRUNC(f.target_at, 'MM')
        WHERE f.station_code = :station_code
        ORDER BY f.target_at, f.method_name
        """,
        {"station_code": STATION_CODE},
    )
    st.subheader("Actual versus predicted levels")
    st.dataframe(
        dataframe_from_rows(actual_vs_predicted),
        hide_index=True,
        use_container_width=True,
    )

    if st.session_state["role"] in ("ADMIN", "ANALYST"):
        with st.expander("Run a new monthly forecast"):
            horizon = st.number_input(
                "Forecast horizon in months",
                min_value=1,
                max_value=24,
                value=6,
                step=1,
                key="forecast_horizon",
            )
            if st.button("Run forecast comparison", type="primary"):
                call_action(
                    "PKG_USER_INTERFACE.RUN_FORECAST",
                    [STATION_CODE, int(horizon)],
                    ("ADMIN", "ANALYST"),
                )
                st.success("Forecast runs saved.")
                st.rerun()


def show_risk_alerts():
    st.header("Risk Alerts")
    thresholds = query_rows(
        """
        SELECT low_critical_m, low_warning_m, high_warning_m, high_critical_m,
               configured_at, source_file
        FROM V_ACTIVE_RISK_THRESHOLDS
        WHERE station_code = :station_code
        """,
        {"station_code": STATION_CODE},
    )
    if thresholds:
        st.subheader("Configured statistical bands")
        st.dataframe(
            dataframe_from_rows(thresholds),
            hide_index=True,
            use_container_width=True,
        )
        st.caption("Statistical anomaly thresholds are not engineering limits.")
    else:
        st.warning("No active alert bands are configured.")

    status = st.selectbox(
        "Alert status",
        ("All", "OPEN", "ACKNOWLEDGED", "RESOLVED"),
        key="alert_status_filter",
    )
    binds = {
        "station_code": STATION_CODE,
        "alert_status": None if status == "All" else status,
    }
    alerts = query_rows(
        """
        SELECT alert_id, alert_type, severity, alert_message,
               alert_status, created_at, resolved_at
        FROM V_RISK_ALERT_HISTORY
        WHERE station_code = :station_code
          AND (:alert_status IS NULL OR alert_status = :alert_status)
        ORDER BY created_at DESC
        """,
        binds,
    )
    st.dataframe(dataframe_from_rows(alerts), hide_index=True, use_container_width=True)
    export_button(alerts, "Download alerts CSV", "risk-alerts.csv", "alerts_export")

    if st.session_state["role"] in ("ADMIN", "OPERATOR"):
        for alert in alerts:
            if alert["alert_status"] not in ("OPEN", "ACKNOWLEDGED"):
                continue
            label = f"Alert {alert['alert_id']} - {alert['severity']} ({alert['alert_status']})"
            left, right = st.columns([3, 1])
            left.write(label)
            if alert["alert_status"] == "OPEN":
                if right.button("Acknowledge", key=f"ack_{alert['alert_id']}"):
                    call_action(
                        "PKG_USER_INTERFACE.ACKNOWLEDGE_ALERT",
                        [alert["alert_id"]],
                        ("ADMIN", "OPERATOR"),
                    )
                    st.rerun()
            if right.button("Resolve", key=f"resolve_{alert['alert_id']}"):
                call_action(
                    "PKG_USER_INTERFACE.RESOLVE_ALERT",
                    [alert["alert_id"]],
                    ("ADMIN", "OPERATOR"),
                )
                st.rerun()


def show_data_management():
    st.header("Data Management")
    batches = query_rows(
        """
        SELECT batch_id, file_name, source_type, batch_status,
               staged_records, pending_records, accepted_records,
               rejected_records, missing_value_records, rejected_percent,
               started_at, completed_at
        FROM V_IMPORT_QUALITY
        ORDER BY batch_id DESC
        """
    )
    st.subheader("Import batches and data quality")
    st.dataframe(dataframe_from_rows(batches), hide_index=True, use_container_width=True)
    export_button(
        batches,
        "Download import quality report",
        "import-quality.csv",
        "import_quality_export",
    )

    sources = query_rows(
        """
        SELECT source_code, source_name, source_type, start_date, end_date,
               description
        FROM DATA_SOURCES
        ORDER BY source_type
        """
    )
    st.subheader("Registered data sources")
    st.dataframe(dataframe_from_rows(sources), hide_index=True, use_container_width=True)

    if st.session_state["role"] == "ADMIN":
        rejected = query_rows(
            """
            SELECT r.batch_id, b.file_name, ds.source_type,
                   r.source_row_number,
                   DBMS_LOB.SUBSTR(r.raw_record, 1000, 1) raw_record_preview,
                   r.rejection_reason, r.rejected_at
            FROM REJECTED_RECORDS r
            JOIN IMPORT_BATCHES b ON b.batch_id = r.batch_id
            JOIN DATA_SOURCES ds ON ds.source_id = b.source_id
            ORDER BY r.rejected_at DESC
            FETCH FIRST 1000 ROWS ONLY
            """,
            roles=("ADMIN",),
        )
        st.subheader("Rejected-record details (administrator)")
        st.dataframe(
            dataframe_from_rows(rejected),
            hide_index=True,
            use_container_width=True,
        )
        export_button(
            rejected,
            "Download rejected-record details",
            "rejected-records.csv",
            "rejected_export",
        )

    if st.session_state["role"] in ("ADMIN", "OPERATOR"):
        if st.button("Process completed pending batches"):
            call_action(
                "PKG_USER_INTERFACE.PROCESS_PENDING_BATCHES",
                [],
                ("ADMIN", "OPERATOR"),
            )
            st.success("Pending completed batches processed.")
            st.rerun()


def show_users_and_audit():
    st.header("User Management & Audit")
    users = query_rows(
        """
        SELECT u.user_id, u.username, u.email, r.role_name,
               u.account_status, u.created_at
        FROM APP_USERS u
        JOIN APP_ROLES r ON r.role_id = u.role_id
        ORDER BY u.username
        """,
        roles=("ADMIN",),
    )
    st.subheader("Registered application accounts")
    st.dataframe(dataframe_from_rows(users), hide_index=True, use_container_width=True)

    with st.expander("Create an application user"):
        with st.form("create_user_form", clear_on_submit=True):
            username = st.text_input("Username", key="new_username")
            email = st.text_input("Email", key="new_email")
            role = st.selectbox("Role", ("ANALYST", "OPERATOR", "VIEWER"), key="new_role")
            password = st.text_input(
                "Temporary password (minimum 12 characters)",
                type="password",
                key="new_password",
            )
            confirmation = st.text_input(
                "Confirm temporary password",
                type="password",
                key="confirm_new_password",
            )
            submitted = st.form_submit_button("Create user")
        if submitted:
            if password != confirmation:
                st.error("The password entries do not match.")
            elif len(password) < 12:
                st.error("The password must contain at least 12 characters.")
            else:
                call_action(
                    "PKG_USER_INTERFACE.CREATE_USER",
                    [username, email, role, password],
                    ("ADMIN",),
                )
                st.success("Application account created.")
                st.rerun()

    active_users = [
        user for user in users
        if user["user_id"] != st.session_state["user_id"]
    ]
    if active_users:
        st.subheader("Activate or deactivate an account")
        selected_user = st.selectbox(
            "Account",
            active_users,
            format_func=lambda user: (
                f"{user['username']} ({user['role_name']}, "
                f"{user['account_status']})"
            ),
        )
        new_status = st.selectbox(
            "New account status",
            ("ACTIVE", "INACTIVE", "LOCKED"),
            key="account_status_update",
        )
        if st.button("Update account status"):
            call_action(
                "PKG_USER_INTERFACE.SET_USER_STATUS",
                [selected_user["user_id"], new_status],
                ("ADMIN",),
            )
            st.success("Account status updated.")
            st.rerun()

    st.subheader("Audit history")
    action_options = (
        "All",
        "INSERT",
        "UPDATE",
        "DELETE",
        "LOGIN",
        "LOGOUT",
        "IMPORT",
        "FORECAST",
        "OTHER",
    )
    action_filter = st.selectbox("Action type", action_options)
    entity_filter = st.text_input("Entity contains", key="audit_entity_filter")
    audit = query_rows(
        """
        SELECT a.audit_id, u.username, a.action_type, a.entity_name,
               a.entity_id, a.action_description,
               DBMS_LOB.SUBSTR(a.old_values, 1000, 1) old_values,
               DBMS_LOB.SUBSTR(a.new_values, 1000, 1) new_values,
               a.performed_at
        FROM AUDIT_LOG a
        LEFT JOIN APP_USERS u ON u.user_id = a.user_id
        WHERE (:action_type IS NULL OR a.action_type = :action_type)
          AND (:entity_filter IS NULL
               OR LOWER(a.entity_name) LIKE '%' || LOWER(:entity_filter) || '%')
        ORDER BY a.performed_at DESC
        FETCH FIRST 1000 ROWS ONLY
        """,
        {
            "action_type": None if action_filter == "All" else action_filter,
            "entity_filter": entity_filter.strip() or None,
        },
        roles=("ADMIN",),
    )
    st.dataframe(dataframe_from_rows(audit), hide_index=True, use_container_width=True)
    export_button(audit, "Download audit log", "audit-log.csv", "audit_export")


def ai_sources(intent):
    return AI_SOURCE_VIEWS.get(intent, "No database query used")


def answer_ai_question(question):
    classification = ask_system.classify_question(question)
    intent = classification["intent"]
    if intent in {
        "unsupported",
        "capabilities",
        "daily_forecast_unavailable",
        "needs_year",
        "needs_year_range",
        "needs_extreme",
        "needs_period",
    }:
        return ask_system.format_answer(intent, None), ai_sources(intent)

    cursor = st.session_state["db_connection"].cursor()
    try:
        cursor.callproc("PKG_SECURITY.REQUIRE_ANY_ROLE", list(ALL_ROLES))
        data = ask_system.query_view(
            cursor,
            intent,
            year=classification.get("year"),
            start_year=classification.get("start_year"),
            end_year=classification.get("end_year"),
            extreme=classification.get("extreme"),
            period=classification.get("period"),
        )
    finally:
        cursor.close()

    answer = ask_system.format_answer(
        intent,
        data,
        year=classification.get("year"),
        start_year=classification.get("start_year"),
        end_year=classification.get("end_year"),
        extreme=classification.get("extreme"),
        period=classification.get("period"),
    )
    return answer, ai_sources(intent)


def show_ai_assistant():
    st.header("Ask Your System")
    st.caption(
        f"Local Ollama model: {ask_system.OLLAMA_MODEL}. "
        "Answers use stored Oracle data, not a live sensor feed."
    )
    if "chat_history" not in st.session_state:
        st.session_state["chat_history"] = []

    if st.button("Clear conversation"):
        st.session_state["chat_history"] = []
        st.rerun()

    for index, message in enumerate(st.session_state["chat_history"]):
        with st.chat_message(message["role"]):
            st.markdown(message["content"])
            if message["role"] == "assistant":
                st.caption(f"Data source: {message['source']}")
                left, right = st.columns(2)
                if left.button("Helpful", key=f"feedback_yes_{index}"):
                    message["feedback"] = "helpful"
                if right.button("Not helpful", key=f"feedback_no_{index}"):
                    message["feedback"] = "not helpful"
                if message.get("feedback"):
                    st.caption(f"Feedback: {message['feedback']}")

    suggestions = (
        "What is the latest stored water level?",
        "Give me an operational planning summary.",
        "Are there monitoring gaps?",
        "How do the saved monthly forecasts compare?",
    )
    selected_suggestion = st.selectbox(
        "Suggested questions",
        ("Choose a question",) + suggestions,
        key="ai_suggestion",
    )
    if st.button("Ask suggested question", disabled=selected_suggestion == "Choose a question"):
        st.session_state["pending_question"] = selected_suggestion
        st.rerun()

    prompt = st.chat_input("Ask a question about Lake Burera")
    question = prompt or st.session_state.pop("pending_question", None)
    if not question:
        return

    st.session_state["chat_history"].append(
        {"role": "user", "content": question}
    )
    with st.chat_message("user"):
        st.markdown(question)
    with st.chat_message("assistant"):
        with st.spinner("Checking the supported data and preparing an answer..."):
            try:
                answer, source = answer_ai_question(question)
            except (RuntimeError, ValueError, oracledb.Error) as error:
                st.error(f"I couldn't complete that answer: {error}")
                answer = None
                source = "No answer returned"
        if answer is not None:
            st.markdown(answer)
            st.caption(f"Data source: {source}")
            st.session_state["chat_history"].append(
                {
                    "role": "assistant",
                    "content": answer,
                    "source": source,
                    "feedback": None,
                }
            )


def main():
    st.set_page_config(
        page_title="Lake Burera Monitoring",
        layout="wide",
    )
    st.title("Lake Burera Water-Level Monitoring")
    st.caption("Ntaruka station - Lake Burera - Rwanda")

    if "db_connection" not in st.session_state:
        login()
        return

    sidebar = st.sidebar
    sidebar.write(
        f"Signed in as **{st.session_state['username']}** "
        f"({st.session_state['role']})"
    )
    if sidebar.button("Sign out"):
        logout()
        st.session_state.pop("chat_history", None)
        st.session_state.pop("pending_question", None)
        st.rerun()

    available_pages = [
        page for page in PAGE_ROLES if has_page_access(page, st.session_state["role"])
    ]
    page = sidebar.radio("Navigate", available_pages)
    try:
        query_rows(
            "SELECT 1 AS authenticated FROM DUAL",
            roles=PAGE_ROLES[page],
        )
        if page == "Dashboard":
            show_dashboard()
        elif page == "Water Monitoring":
            show_water_monitoring()
        elif page == "Historical & Seasonal Analysis":
            show_historical_analysis()
        elif page == "Forecasting":
            show_forecasting()
        elif page == "Risk Alerts":
            show_risk_alerts()
        elif page == "Data Management":
            show_data_management()
        elif page == "Users & Audit":
            show_users_and_audit()
        elif page == "Ask Your System":
            show_ai_assistant()
    except oracledb.Error as error:
        st.error(f"Oracle operation failed: {error}")
        st.info("If your account was deactivated, sign in again with an active account.")


if __name__ == "__main__":
    main()
