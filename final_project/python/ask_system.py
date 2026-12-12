"""Read-only, view-scoped question answering for Cyber Incident Tracker."""
from __future__ import annotations

import getpass
import json
import os
import re
from dataclasses import dataclass
from typing import Any

import oracledb
import requests


@dataclass(frozen=True)
class ViewQuery:
    name: str
    sql: str


# SQL is fixed and allowlisted. User text is never interpolated into SQL.
VIEW_QUERIES: dict[str, ViewQuery] = {
    "overview": ViewQuery("vw_ai_overview", "SELECT * FROM vw_ai_overview"),
    "country": ViewQuery(
        "vw_ai_country_totals",
        "SELECT country_code,country_name,incident_count FROM vw_ai_country_totals "
        "ORDER BY incident_count DESC FETCH FIRST 10 ROWS ONLY",
    ),
    "source_ip": ViewQuery(
        "vw_ai_source_ip_totals",
        "SELECT source_ip,incident_count FROM vw_ai_source_ip_totals "
        "ORDER BY incident_count DESC FETCH FIRST 10 ROWS ONLY",
    ),
    "host": ViewQuery(
        "vw_ai_host_totals",
        "SELECT host_code,incident_count FROM vw_ai_host_totals "
        "ORDER BY incident_count DESC FETCH FIRST 10 ROWS ONLY",
    ),
    "protocol": ViewQuery(
        "vw_ai_protocol_totals",
        "SELECT protocol_code,incident_count FROM vw_ai_protocol_totals "
        "ORDER BY incident_count DESC FETCH FIRST 10 ROWS ONLY",
    ),
    "type": ViewQuery(
        "vw_ai_type_totals",
        "SELECT type_code,type_label,incident_count FROM vw_ai_type_totals "
        "ORDER BY incident_count DESC FETCH FIRST 10 ROWS ONLY",
    ),
    "port": ViewQuery(
        "vw_ai_destination_ports",
        "SELECT protocol_code,destination_port,incident_count FROM vw_ai_destination_ports "
        "ORDER BY incident_count DESC FETCH FIRST 10 ROWS ONLY",
    ),
    "daily": ViewQuery(
        "vw_ai_daily_totals",
        "SELECT event_day,incident_count,critical_count FROM vw_ai_daily_totals "
        "ORDER BY event_day",
    ),
    "hour": ViewQuery(
        "vw_ai_hourly_totals",
        "SELECT event_hour,incident_count FROM vw_ai_hourly_totals ORDER BY incident_count DESC",
    ),
    "quality": ViewQuery(
        "vw_ai_import_quality",
        "SELECT batch_id,batch_status,raw_row_count,loaded_row_count,rejected_row_count,"
        "retained_duplicate_count,loaded_pct FROM vw_ai_import_quality ORDER BY batch_id DESC FETCH FIRST 5 ROWS ONLY",
    ),
    "forecast": ViewQuery(
        "vw_ai_forecasts",
        "SELECT forecast_id,forecast_date,predicted_value,baseline_value,warning_threshold,"
        "method_name,test_mae,created_at FROM vw_ai_forecasts ORDER BY forecast_date DESC FETCH FIRST 10 ROWS ONLY",
    ),
}


def _route(question: str) -> str | None:
    q = question.casefold()
    if any(w in q for w in ("country", "countries", "origin", "nation")):
        return "country"
    if any(w in q for w in ("source ip", "ip address", "ip addresses", "address responsible")):
        return "source_ip"
    if any(w in q for w in ("host", "machine", "server", "honeypot")):
        return "host"
    if any(w in q for w in ("protocol",)) and any(w in q for w in ("port", "target")):
        return "port"
    if any(w in q for w in ("port", "service")):
        return "port"
    if any(w in q for w in ("protocol", "tcp", "udp", "icmp")):
        return "protocol"
    if any(w in q for w in ("type", "attack", "event class")):
        return "type"
    if any(w in q for w in ("hour", "hourly", "time of day", "time-of-day")):
        return "hour"
    if any(w in q for w in ("forecast", "prediction", "predicted", "forecasted")):
        return "forecast"
    if any(w in q for w in ("day", "date", "time", "when", "busy", "trend", "forecast")):
        return "daily"
    if any(w in q for w in ("reject", "load", "import", "duplicate", "quality")):
        return "quality"
    if any(w in q for w in ("total", "overall", "summary", "how many", "range", "period")):
        return "overview"
    return None


def _connection(
    *, db_user: str | None = None, db_password: str | None = None, dsn: str | None = None,
    app_user: str | None = None, app_password: str | None = None,
) -> oracledb.Connection:
    user = db_user or os.getenv("CYBER_AI_USER", "CYBER_AI_READER")
    password = db_password or os.getenv("CYBER_AI_PASSWORD") or getpass.getpass("Read-only Oracle password: ")
    dsn_value = dsn or os.getenv("CYBER_AI_DSN", "localhost:1521/XEPDB1")
    app_username = app_user or os.getenv("CYBER_APP_USER") or input("Application username: ")
    app_secret = app_password or os.getenv("CYBER_APP_PASSWORD") or getpass.getpass("Application password: ")
    conn = oracledb.connect(user=user, password=password, dsn=dsn_value)
    conn.current_schema = os.getenv("CYBER_SCHEMA", "CYBER_OWNER")
    try:
        with conn.cursor() as cursor:
            cursor.execute("SET TRANSACTION READ ONLY")
            cursor.callproc("cyber_ai_auth_pkg.login_read_only", [app_username, app_secret])
            cursor.callproc("cyber_ai_auth_pkg.require_any_role", [
                "SECURITY_ANALYST", "IT_ADMIN", "SYSTEM_ADMIN", "DECISION_MAKER", "DATA_IMPORTER"
            ])
        return conn
    except Exception:
        conn.close()
        raise


def authorized_readonly_connection(**credentials: str) -> oracledb.Connection:
    """Open a database session scoped to approved aggregate views and app roles."""
    return _connection(**credentials)


def _read_view(conn: oracledb.Connection, query: ViewQuery) -> list[dict[str, Any]]:
    with conn.cursor() as cursor:
        cursor.execute(query.sql)
        names = [d[0].lower() for d in cursor.description]
        return [dict(zip(names, row)) for row in cursor.fetchall()]


def read_approved_view(
    view_name: str, *, db_user: str | None = None, db_password: str | None = None,
    dsn: str | None = None, app_user: str | None = None, app_password: str | None = None,
) -> list[dict[str, Any]]:
    """Fetch rows from one predefined view query; arbitrary SQL is not accepted."""
    query = next((q for q in VIEW_QUERIES.values() if q.name == view_name), None)
    if query is None:
        raise ValueError("That view is not on the approved read-only list.")
    conn = _connection(db_user=db_user, db_password=db_password, dsn=dsn,
                       app_user=app_user, app_password=app_password)
    try:
        return _read_view(conn, query)
    finally:
        conn.rollback()
        conn.close()


def _json_default(value: Any) -> str:
    return value.isoformat() if hasattr(value, "isoformat") else str(value)


def _numbers_are_grounded(answer: str, payload: str) -> bool:
    data_numbers = {re.sub(r",", "", n) for n in re.findall(r"(?<![A-Za-z])\d[\d,]*(?:\.\d+)?", payload)}
    answer_numbers = {re.sub(r",", "", n) for n in re.findall(r"(?<![A-Za-z])\d[\d,]*(?:\.\d+)?", answer)}
    return answer_numbers.issubset(data_numbers)


def _fallback(rows: list[dict[str, Any]], view_name: str) -> str:
    if not rows:
        return f"No rows are available in {view_name}. Load and promote a source batch first."
    if view_name == "vw_ai_overview":
        row = rows[0]
        if not row["incident_count"]:
            return f"There are no loaded incident observations yet. Evidence: {view_name}."
        return (f"The views contain {row['incident_count']} loaded incident observations, covering "
                f"{row['first_event_at']} through {row['last_event_at']}. "
                f"High severity: {row['high_count']}; critical severity: {row['critical_count']}. "
                f"Evidence: {view_name}.")
    if view_name == "vw_ai_forecasts":
        row = rows[0]
        return (f"The latest saved forecast is {row['predicted_value']} for {row['forecast_date']} "
                f"using {row['method_name']}; its review threshold is {row['warning_threshold']}. "
                f"Evidence: {view_name}.")
    if view_name == "vw_ai_import_quality":
        row = rows[0]
        return (f"Import batch {row['batch_id']} is {row['batch_status']}: "
                f"{row['loaded_row_count']} of {row['raw_row_count']} rows loaded and "
                f"{row['rejected_row_count']} rejected. Evidence: {view_name}.")
    if view_name == "vw_ai_daily_totals":
        row = max(rows, key=lambda item: item["incident_count"])
        return (f"The busiest recorded date is {row['event_day']} with {row['incident_count']} "
                f"observations. Evidence: {view_name}.")
    if view_name == "vw_ai_country_totals":
        row = rows[0]
        return f"{row['country_name']} has the most recorded events ({row['incident_count']}). Evidence: {view_name}."
    if view_name == "vw_ai_source_ip_totals":
        row = rows[0]
        return f"The most frequent source IP in the approved results is {row['source_ip']} ({row['incident_count']} observations). Evidence: {view_name}."
    if view_name == "vw_ai_host_totals":
        row = rows[0]
        return f"{row['host_code']} has the highest recorded count ({row['incident_count']}). Evidence: {view_name}."
    if view_name == "vw_ai_protocol_totals":
        row = rows[0]
        return f"{row['protocol_code']} is the most frequent protocol ({row['incident_count']} observations). Evidence: {view_name}."
    if view_name == "vw_ai_destination_ports":
        row = rows[0]
        return (f"The most frequent protocol and destination port are {row['protocol_code']} / "
                f"{row['destination_port']} ({row['incident_count']} observations). Evidence: {view_name}.")
    if view_name == "vw_ai_type_totals":
        row = rows[0]
        return f"The most frequent recorded event type is {row['type_label']} ({row['incident_count']} observations). Evidence: {view_name}."
    if view_name == "vw_ai_hourly_totals":
        row = rows[0]
        return f"Recorded hour {row['event_hour']} has the most observations ({row['incident_count']}). Evidence: {view_name}."
    first = rows[0]
    label = next((str(v) for k, v in first.items() if k not in {"incident_count", "critical_count", "event_day", "batch_id", "loaded_pct", "raw_row_count", "loaded_row_count", "rejected_row_count", "retained_duplicate_count", "test_mae", "predicted_value", "baseline_value", "warning_threshold"} and v is not None), "top row")
    count = first.get("incident_count", first.get("loaded_row_count", first.get("predicted_value", "not recorded")))
    return f"The highest-count row in {view_name} is {label} with {count} observations. Evidence: {view_name}."


def answer_question(
    question: str, *, db_user: str | None = None, db_password: str | None = None,
    dsn: str | None = None, app_user: str | None = None, app_password: str | None = None,
) -> str:
    """Answer a natural-language question from one aggregate view, read-only."""
    if not question or not question.strip():
        return "Type a question about the loaded incidents, hosts, sources, ports, timing, or import quality."
    route = _route(question)
    if route is None:
        return "I cannot answer that from the approved aggregate views. Ask about countries, source IPs, hosts, protocols, ports, event types, time, or import quality."

    query = VIEW_QUERIES[route]
    conn = _connection(db_user=db_user, db_password=db_password, dsn=dsn,
                       app_user=app_user, app_password=app_password)
    try:
        rows = _read_view(conn, query)
    finally:
        conn.rollback()
        conn.close()

    if not rows:
        return f"No results are available in {query.name}. Load and promote a source batch first."
    payload = json.dumps(rows, default=_json_default, ensure_ascii=False)
    prompt = (
        "You answer questions for a cyber incident database. Use only the JSON rows below. "
        "Do not use general knowledge, infer who caused an event, claim causation, or add facts. "
        "If the rows do not answer the question, say that the approved data does not contain the answer. "
        "Use only numeric values that appear exactly in the rows. Keep the answer short and cite the view name.\n\n"
        f"Question: {question.strip()}\nRead-only view: {query.name}\nRows: {payload}"
    )
    try:
        response = requests.post(
            os.getenv("OLLAMA_URL", "http://localhost:11434/api/generate"),
            json={"model": os.getenv("OLLAMA_MODEL", "llama3.2:3b"), "prompt": prompt, "stream": False},
            timeout=120,
        )
        response.raise_for_status()
        candidate = response.json().get("response", "").strip()
        if candidate and _numbers_are_grounded(candidate, payload) and query.name.lower() in candidate.lower():
            return candidate
    except (requests.RequestException, ValueError, KeyError):
        pass
    return _fallback(rows, query.name)


if __name__ == "__main__":
    question = input("Ask the Cyber Incident Tracker: ")
    print(answer_question(question))
