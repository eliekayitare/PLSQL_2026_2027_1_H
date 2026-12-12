"""Small presentation UI for the Cyber Incident Tracker Oracle project."""
from __future__ import annotations

import os
from typing import Any

import numpy as np
import oracledb
import pandas as pd
import streamlit as st
from dotenv import load_dotenv

from python import ask_system


load_dotenv()
st.set_page_config(page_title="Cyber Incident Tracker", page_icon="🛡️", layout="wide")


def oracle_message(exc: Exception) -> str:
    """Return Oracle's actionable message without dumping a Python traceback."""
    message = str(exc).strip()
    for line in message.splitlines():
        if "ORA-" in line or "DPY-" in line:
            return line.strip()
    return message or "Oracle request failed. Check the Oracle connection settings."


def app_credentials() -> tuple[str, str]:
    username = st.session_state.get("app_username", "")
    password = st.session_state.get("app_password", "")
    if not username or not password:
        raise RuntimeError("Sign in with your Cyber Incident Tracker account in the left panel first.")
    return username, password


def writer_connect() -> oracledb.Connection:
    db_password = os.getenv("CYBER_WRITER_PASSWORD")
    if not db_password:
        raise RuntimeError("Set CYBER_WRITER_PASSWORD in your local .env file. See PRESENTATION_GUIDE.md.")
    conn = oracledb.connect(
        user=os.getenv("CYBER_WRITER_USER", "CYBER_ANALYST_WRITER"),
        password=db_password,
        dsn=os.getenv("CYBER_WRITER_DSN", "localhost:1521/XEPDB1"),
    )
    conn.current_schema = os.getenv("CYBER_SCHEMA", "CYBER_OWNER")
    return conn


def reader_credentials() -> dict[str, str]:
    username, password = app_credentials()
    db_password = os.getenv("CYBER_AI_PASSWORD")
    if not db_password:
        raise RuntimeError("Set CYBER_AI_PASSWORD in your local .env file. See PRESENTATION_GUIDE.md.")
    return {
        "db_user": os.getenv("CYBER_AI_USER", "CYBER_AI_READER"),
        "db_password": db_password,
        "dsn": os.getenv("CYBER_AI_DSN", "localhost:1521/XEPDB1"),
        "app_user": username,
        "app_password": password,
    }


def read_view(view_name: str) -> list[dict[str, Any]]:
    return ask_system.read_approved_view(view_name, **reader_credentials())


def writer_call(procedure: str, arguments: list[Any]) -> None:
    """Log in afresh, invoke one PL/SQL action, and commit its recorded work."""
    username, password = app_credentials()
    connection = writer_connect()
    try:
        with connection.cursor() as cursor:
            cursor.callproc("cyber_ui_pkg.login", [username, password])
            cursor.callproc(procedure, arguments)
        connection.commit()
    except Exception:
        connection.rollback()
        raise
    finally:
        connection.close()


def writer_rows(procedure: str) -> pd.DataFrame:
    """Read the role-checked ref cursor returned by a PL/SQL package procedure."""
    username, password = app_credentials()
    connection = writer_connect()
    try:
        with connection.cursor() as cursor:
            cursor.callproc("cyber_ui_pkg.login", [username, password])
            result_cursor = connection.cursor()
            try:
                cursor.callproc(procedure, [result_cursor])
                names = [column[0].lower() for column in result_cursor.description]
                rows = result_cursor.fetchall()
                return pd.DataFrame(rows, columns=names)
            finally:
                result_cursor.close()
    finally:
        connection.close()


def import_source_file(filename: str) -> int:
    username, password = app_credentials()
    connection = writer_connect()
    try:
        with connection.cursor() as cursor:
            cursor.callproc("cyber_ui_pkg.login", [username, password])
            batch_id = cursor.var(oracledb.NUMBER)
            cursor.callproc("cyber_ui_pkg.import_kaggle_file", [filename, batch_id])
            value = int(batch_id.getvalue())
        connection.commit()
        return value
    except Exception:
        connection.rollback()
        raise
    finally:
        connection.close()


def save_forecast(forecast_date: pd.Timestamp, predicted: float, baseline: float,
                  threshold: float, method: str, test_mae: float) -> None:
    notes = "Selected as the lower-MAE method in the chronological holdout comparison."
    writer_call("cyber_ui_pkg.save_forecast", [
        forecast_date.to_pydatetime(), float(predicted), float(baseline), float(threshold),
        method, float(test_mae), notes,
    ])


def forecast_metrics(daily_rows: list[dict[str, Any]]) -> tuple[pd.DataFrame, dict[str, Any]]:
    frame = pd.DataFrame(daily_rows)
    if frame.empty:
        raise ValueError("No daily totals are available yet. Import and promote the source data first.")
    frame["event_day"] = pd.to_datetime(frame["event_day"])
    series = (frame.set_index("event_day")["incident_count"].astype(float)
              .sort_index().asfreq("D", fill_value=0))
    split = max(14, int(len(series) * 0.80))
    if len(series) - split < 1:
        raise ValueError("At least 15 days are required to compare the forecast methods.")
    actual = series.iloc[split:]
    naive = series.shift(1)
    moving7 = series.shift(1).rolling(7, min_periods=1).mean()

    scores: dict[str, dict[str, float]] = {}
    for name, prediction in [("Last-day naive", naive), ("Trailing 7-day mean", moving7)]:
        errors = actual - prediction.loc[actual.index]
        scores[name] = {
            "mae": float(errors.abs().mean()),
            "rmse": float(np.sqrt((errors ** 2).mean())),
        }
    chosen = min(scores, key=lambda name: scores[name]["mae"])
    baseline = float(series.iloc[-1])
    prediction = baseline if chosen == "Last-day naive" else float(series.tail(7).mean())
    threshold = float(series.iloc[:split].quantile(0.90))
    result = {
        "scores": scores,
        "chosen": chosen,
        "prediction": prediction,
        "baseline": baseline,
        "threshold": threshold,
        "forecast_date": series.index[-1] + pd.Timedelta(days=1),
        "series": series,
    }
    return frame, result


def try_login(username: str, password: str) -> None:
    if not username.strip() or not password:
        st.sidebar.error("Enter both application username and password.")
        return
    connection = None
    try:
        connection = writer_connect()
        with connection.cursor() as cursor:
            cursor.callproc("cyber_ui_pkg.login", [username.strip(), password])
        connection.commit()
        st.session_state.app_username = username.strip()
        st.session_state.app_password = password
        st.sidebar.success("Signed in. Oracle rechecks the account and role for every action.")
    except Exception as exc:
        if connection is not None:
            connection.rollback()
        st.sidebar.error(oracle_message(exc))
    finally:
        if connection is not None:
            connection.close()


st.title("🛡️ Cyber Incident Tracker")
st.caption("A presentation console for reviewing real honeypot observations, asking questions, and recording role-checked investigation actions.")

with st.sidebar:
    st.subheader("Application sign in")
    st.caption("These are the project's application credentials created in Oracle, not the CYBER_* database connection account.")
    with st.form("sign_in_form"):
        entered_username = st.text_input("Application username", value=st.session_state.get("app_username", ""))
        entered_password = st.text_input("Application password", type="password")
        sign_in = st.form_submit_button("Sign in", use_container_width=True)
    if sign_in:
        try_login(entered_username, entered_password)
    if st.session_state.get("app_username"):
        st.caption(f"Signed in as **{st.session_state.app_username}**")
        if st.button("Sign out", use_container_width=True):
            st.session_state.pop("app_username", None)
            st.session_state.pop("app_password", None)
            st.session_state.pop("chat_history", None)
            st.rerun()
    st.divider()
    st.caption("Technical Oracle reader and writer accounts are set in the local `.env` file. Never commit that file.")

if not st.session_state.get("app_username"):
    st.info("Sign in with a project application account to load live results. After Oracle is configured, use the pages on the left to present the dashboard, grounded Q&A, forecast, investigations, and import workflow.")
    st.image("screenshots/sql_developer_interface_preview.png", caption="Project workflow preview — live figures appear after Oracle is connected.", use_container_width=True)
    st.stop()

page = st.sidebar.radio("Presentation pages", ["Dashboard", "Ask the system", "Forecast", "Investigations", "Import data"])

if page == "Dashboard":
    st.header("Live incident overview")
    try:
        overview = read_view("vw_ai_overview")
        if not overview:
            st.warning("No promoted incident data is available. Use Import data after the Oracle external table is configured.")
            st.stop()
        summary = overview[0]
        if not summary["incident_count"]:
            st.warning("The database is connected, but no observations are loaded yet. Use Import data after the Oracle external table is configured.")
            st.stop()
        first, second, third, fourth = st.columns(4)
        first.metric("Observations", f"{summary['incident_count']:,}")
        second.metric("High severity", f"{summary['high_count']:,}")
        third.metric("Critical severity", f"{summary['critical_count']:,}")
        fourth.metric("Repeated fingerprints", f"{summary['repeated_fingerprint_count']:,}")
        st.caption(f"Observed period: {summary['first_event_at']} to {summary['last_event_at']}. Source records are historical honeypot observations.")

        country_rows = read_view("vw_ai_country_totals")
        protocol_rows = read_view("vw_ai_protocol_totals")
        daily_rows = read_view("vw_ai_daily_totals")
        left, right = st.columns(2)
        with left:
            st.subheader("Most recorded source countries")
            countries = pd.DataFrame(country_rows).head(10)
            if not countries.empty:
                st.bar_chart(countries.set_index("country_name")["incident_count"])
        with right:
            st.subheader("Observations by protocol")
            protocols = pd.DataFrame(protocol_rows).sort_values("incident_count", ascending=False)
            if not protocols.empty:
                st.bar_chart(protocols.set_index("protocol_code")["incident_count"])
        st.subheader("Daily event volume")
        daily = pd.DataFrame(daily_rows)
        if not daily.empty:
            daily["event_day"] = pd.to_datetime(daily["event_day"])
            st.line_chart(daily.set_index("event_day")[["incident_count", "critical_count"]])
        st.caption("Counts are observations in the supplied dataset. Geolocation labels do not verify attacker identity.")
    except Exception as exc:
        st.error(oracle_message(exc))

elif page == "Ask the system":
    st.header("Ask the system")
    st.write("Ask in plain language. The assistant can use only the approved `VW_AI_*` views; it cannot access raw tables or change anything.")
    st.caption("Try: Which countries have the most recorded events? · What was the latest saved forecast? · How many rows were rejected?")
    if "chat_history" not in st.session_state:
        st.session_state.chat_history = []
    for item in st.session_state.chat_history:
        with st.chat_message(item["role"]):
            st.markdown(item["content"])
    question = st.chat_input("Ask about countries, hosts, protocols, ports, time, forecasts, or import quality")
    if question:
        st.session_state.chat_history.append({"role": "user", "content": question})
        with st.chat_message("user"):
            st.markdown(question)
        with st.chat_message("assistant"):
            with st.spinner("Checking the approved Oracle views…"):
                try:
                    credentials = reader_credentials()
                    response = ask_system.answer_question(question, **credentials)
                except Exception as exc:
                    response = f"Oracle could not answer this question: {oracle_message(exc)}"
            st.markdown(response)
        st.session_state.chat_history.append({"role": "assistant", "content": response})

elif page == "Forecast":
    st.header("Daily volume forecast")
    st.write("Compares a last-day estimate with a trailing seven-day mean on a chronological 80/20 holdout. The lower-MAE method is selected and can be saved through PL/SQL.")
    try:
        _, result = forecast_metrics(read_view("vw_ai_daily_totals"))
        one, two, three, four = st.columns(4)
        one.metric("Next date", result["forecast_date"].strftime("%Y-%m-%d"))
        two.metric("Selected estimate", f"{result['prediction']:,.0f}")
        three.metric("Training 90th percentile", f"{result['threshold']:,.1f}")
        four.metric("Selected method", result["chosen"])
        score_data = pd.DataFrame(result["scores"]).T.rename_axis("method")
        st.subheader("Holdout comparison")
        st.dataframe(score_data.style.format({"mae": "{:,.3f}", "rmse": "{:,.3f}"}), use_container_width=True)
        chart = result["series"].tail(45).rename("observations").to_frame()
        forecast_day = result["forecast_date"]
        chart.loc[forecast_day, "estimate"] = result["prediction"]
        chart.loc[forecast_day, "warning threshold"] = result["threshold"]
        st.line_chart(chart)
        st.caption("The dataset covers 2013. This is an educational historical forecast, not current threat intelligence.")
        if st.button("Save this forecast in Oracle", type="primary"):
            try:
                save_forecast(forecast_day, result["prediction"], result["baseline"],
                              result["threshold"], result["chosen"], result["scores"][result["chosen"]]["mae"])
                st.success("Forecast saved. Oracle records the user and time; the database trigger checks the warning threshold.")
            except Exception as exc:
                st.error(oracle_message(exc))
    except Exception as exc:
        st.error(oracle_message(exc))

elif page == "Investigations":
    st.header("Investigation workbench")
    st.write("The list and actions are returned by role-checked PL/SQL procedures. Oracle validates status transitions and records notes, actors, and timestamps.")
    try:
        incidents = writer_rows("cyber_ui_pkg.list_open_incidents")
        alerts = writer_rows("cyber_ui_pkg.list_open_alerts")
    except Exception as exc:
        st.error(oracle_message(exc))
        st.stop()

    st.subheader("Open incidents")
    if incidents.empty:
        st.info("There are no incidents in NEW or INVESTIGATING status.")
    else:
        st.dataframe(incidents, use_container_width=True, hide_index=True)
        records = {int(row["incident_id"]): row for row in incidents.to_dict("records")}
        selected_id = st.selectbox("Choose an incident", list(records), format_func=lambda row_id: (
            f"#{row_id} · {records[row_id]['severity_code']} · {records[row_id]['host_code']} · {records[row_id]['status_code']}"
        ))
        selected = records[selected_id]
        incident_id = int(selected["incident_id"])
        left, right = st.columns(2)
        with left:
            with st.form("status_form"):
                st.markdown(f"**Change status for incident #{incident_id}**")
                new_status = st.selectbox("Requested status", ["INVESTIGATING", "RESOLVED", "CLOSED"])
                reason = st.text_input("Reason (required by Oracle)")
                change = st.form_submit_button("Change status")
            if change:
                try:
                    writer_call("cyber_ui_pkg.change_incident_status", [incident_id, new_status, reason])
                    st.success(f"Incident #{incident_id} updated.")
                    st.rerun()
                except Exception as exc:
                    st.error(oracle_message(exc))
        with right:
            with st.form("note_form"):
                st.markdown(f"**Add an investigation note to #{incident_id}**")
                note = st.text_area("Note")
                add_note = st.form_submit_button("Save note")
            if add_note:
                try:
                    writer_call("cyber_ui_pkg.add_investigation_note", [incident_id, note])
                    st.success(f"Note added to incident #{incident_id}.")
                    st.rerun()
                except Exception as exc:
                    st.error(oracle_message(exc))

    st.subheader("Open alerts")
    if alerts.empty:
        st.info("There are no open alerts.")
    else:
        st.dataframe(alerts, use_container_width=True, hide_index=True)
        alert_records = {int(row["alert_id"]): row for row in alerts.to_dict("records")}
        selected_alert_id = st.selectbox("Choose an alert to acknowledge", list(alert_records),
                                         format_func=lambda alert_id: (
                                             f"Alert #{alert_id} · {alert_records[alert_id]['severity_code']} · "
                                             f"{alert_records[alert_id]['alert_code']}"
                                         ))
        selected_alert = alert_records[selected_alert_id]
        if st.button("Acknowledge selected alert"):
            try:
                writer_call("cyber_ui_pkg.acknowledge_alert", [int(selected_alert["alert_id"])])
                st.success(f"Alert #{selected_alert['alert_id']} acknowledged.")
                st.rerun()
            except Exception as exc:
                st.error(oracle_message(exc))

elif page == "Import data":
    st.header("Import source CSV")
    st.write("The PL/SQL loader reads the CSV from Oracle's server-side `DATA_DIR`, stages every source row, cleans valid rows, and preserves rejected rows with reasons.")
    filename = "AWS_Honeypot_marx-geo.csv"
    st.code(f"Oracle DATA_DIR filename: {filename}")
    st.warning("Copy the CSV to the folder accessible to the Oracle database server first. A local laptop path alone is not enough for an external table.")
    if st.button("Run PL/SQL import", type="primary"):
        try:
            with st.spinner("Oracle is staging and cleaning the source file. This may take several minutes…"):
                batch_id = import_source_file(filename)
            st.success(f"Import completed as batch {batch_id}.")
        except Exception as exc:
            st.error(oracle_message(exc))
    st.subheader("Recent load report")
    try:
        reports = pd.DataFrame(read_view("vw_ai_import_quality"))
        if reports.empty:
            st.info("No import batches have been recorded yet.")
        else:
            st.dataframe(reports, use_container_width=True, hide_index=True)
    except Exception as exc:
        st.error(oracle_message(exc))

