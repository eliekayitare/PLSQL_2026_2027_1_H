"""SecondLook's local authentication and scoped case endpoints."""

from functools import wraps
import os
import re
import secrets
from threading import BoundedSemaphore

import oracledb
from flask import Flask, abort, flash, jsonify, redirect, render_template, request, session, url_for

if __package__:
    from .auth import LoginSessions, close_connection
    from .historical_qa import (
        BOROUGH_NAMES, InvalidTopicResponse, OllamaUnavailable, historical_answer, historical_topic,
    )
else:
    from auth import LoginSessions, close_connection
    from historical_qa import (
        BOROUGH_NAMES, InvalidTopicResponse, OllamaUnavailable, historical_answer, historical_topic,
    )

API = "SECONDLOOK.SL_CASE_API."
DEMO_LOGIN = re.compile(r"SL_DEMO_[A-Z0-9_]{1,120}", re.ASCII)
OWNER_ACTION_STATUSES = {"AWAITING_OWNER", "CORRECTION_REQUIRED"}
CLOSED_STATUSES = {"RESOLVED", "WITHDRAWN"}
ROLE_NAMES = {
    "OWNER": "Property Owner",
    "INSPECTOR": "Inspector",
    "REVIEWER": "Review Officer",
    "SUPERVISOR": "Supervisor",
}

# Fixed procedure and argument order for each form. Oracle authorizes every write.
CASE_ACTIONS = {
    "respond": ("Respond to finding", "RESPOND_AS_OWNER", ("decision", "reason")),
    "evidence": ("Add evidence reference", "ADD_OWNER_EVIDENCE",
                 ("evidence_type", "file_reference", "explanation")),
    "report-correction": ("Report correction", "REPORT_CORRECTION", ("description",)),
    "record-finding": ("Record finding", "RECORD_FINDING", ("reason",)),
    "verify-finding": ("Verify finding", "VERIFY_FINDING", ("decision", "reason")),
    "verify-correction": ("Verify correction", "VERIFY_CORRECTION", ("decision", "reason")),
    "review": ("Record review decision", "REVIEW_DISPUTE", ("decision", "reason")),
    "assign-inspector": ("Assign inspector", "ASSIGN_STAFF", ("staff_id",)),
    "assign-reviewer": ("Assign review officer", "ASSIGN_STAFF", ("staff_id",)),
    "extend-deadline": ("Extend deadline", "EXTEND_DEADLINE", ("days", "reason")),
}
DECISIONS = {
    "respond": (("ACCEPT", "Accept and correct"), ("DISPUTE", "Dispute")),
    "verify-finding": (("SUPPORTED", "Supported"), ("NOT_SUPPORTED", "Not supported")),
    "verify-correction": (("VERIFIED", "Verified"), ("REJECTED", "Needs further correction")),
    "review": (("CONFIRM", "Confirm"), ("WITHDRAW", "Withdraw"),
               ("MORE_EVIDENCE", "Request further verification")),
}
TEXT_LIMITS = {"reason": 2000, "description": 2000, "evidence_type": 40,
               "file_reference": 500, "explanation": 1000, "source_record_id": 60}


def available_actions(role, case):
    status = case["status"]
    if status in CLOSED_STATUSES:
        return []
    if role == "OWNER":
        actions = []
        if status == "AWAITING_OWNER":
            actions.append("respond")
        if status in {"AWAITING_OWNER", "UNDER_REVIEW", "CORRECTION_REQUIRED", "VERIFICATION_PENDING"} or (
            status == "ASSIGNED" and case["has_finding"]
        ):
            actions.append("evidence")
        if status == "CORRECTION_REQUIRED":
            actions.append("report-correction")
        return actions
    if role == "INSPECTOR":
        if status == "ASSIGNED":
            return ["verify-finding" if case["has_finding"] else "record-finding"]
        return ["verify-correction"] if status == "VERIFICATION_PENDING" else []
    if role == "REVIEWER":
        return ["review"] if status == "UNDER_REVIEW" and case["has_finding"] and not case["is_reporter"] else []
    if role != "SUPERVISOR":
        return []
    actions = ["assign-inspector"]
    if status == "UNDER_REVIEW":
        actions.append("assign-reviewer")
    if status in OWNER_ACTION_STATUSES and case["response_deadline"]:
        actions.append("extend-deadline")
    return actions


def form_value(field, action=None):
    value = request.form.get(field, "").strip()
    if field in {"staff_id", "owner_id", "days"}:
        if not value.isascii() or not value.isdecimal() or len(value) > 18:
            raise ValueError("Choose a valid number or account.")
        number = int(value)
        if number < 1 or (field == "days" and number > 30):
            raise ValueError("Choose a valid account or a deadline extension of 1 to 30 days.")
        return number
    if field == "decision":
        if value not in dict(DECISIONS[action]):
            raise ValueError("Choose an available option.")
        return value
    if (not value and field != "explanation") or len(value) > TEXT_LIMITS[field]:
        raise ValueError("Complete the required fields and check their length.")
    return value or None


def profile(connection):
    with connection.cursor() as cursor:
        user_id = cursor.var(int)
        role = cursor.var(str, size=30)
        cursor.callproc(API + "SESSION_PROFILE", [user_id, role])
        return {"user_id": user_id.getvalue(), "role": role.getvalue()}


def cursor_rows(connection, operation, parameters=()):
    with connection.cursor() as cursor, connection.cursor() as results:
        cursor.callproc(API + operation, [*parameters, results])
        columns = [column[0].lower() for column in results.description]
        return [dict(zip(columns, row)) for row in results]


def report_data(connection):
    with (
        connection.cursor() as cursor,
        connection.cursor() as summary,
        connection.cursor() as types,
        connection.cursor() as boroughs,
        connection.cursor() as monthly,
    ):
        cursor.callproc(API + "REPORT_ANALYTICS", [summary, types, boroughs, monthly])
        total, dated, first_date, last_date = summary.fetchall()[0]
        type_counts = types.fetchall()
        borough_counts = [(BOROUGH_NAMES.get(code, code), count) for code, count in boroughs.fetchall()]
        month_counts = monthly.fetchall()

    years = {}
    for month, count in month_counts:
        year = years.setdefault(month.year, {"months": 0, "count": 0})
        year["months"] += 1
        year["count"] += count

    return {
        "violation_count": total, "dated_count": dated,
        "first_date": first_date, "last_date": last_date,
        "early_count": sum(value["count"] for year, value in years.items() if year < 1900),
        "types": type_counts, "boroughs": borough_counts,
        "top_borough": next((row for row in borough_counts if row[0] != "Unknown"), None),
        "monthly": month_counts, "years": years,
        "peak_year": max(years, key=lambda year: years[year]["count"], default=None),
    }


def report_questions(connection):
    with (
        connection.cursor() as cursor,
        connection.cursor() as properties,
        connection.cursor() as type_years,
        connection.cursor() as durations,
        connection.cursor() as date_quality,
        connection.cursor() as open_cases,
        connection.cursor() as outcomes,
    ):
        cursor.callproc(API + "REPORT_QUESTIONS",
                        [properties, type_years, durations, date_quality, open_cases, outcomes])
        missing_dates, excluded_dates = date_quality.fetchall()[0]
        withdrawn, corrected = outcomes.fetchall()[0]
        return {
            "top_properties": properties.fetchall(), "type_years": type_years.fetchall(),
            "longest_durations": durations.fetchall(), "missing_dispositions": missing_dates,
            "excluded_dispositions": excluded_dates, "open_cases": open_cases.fetchall(),
            "review_withdrawn": withdrawn, "review_corrected": corrected,
        }


def csrf_matches(expected, supplied):
    return bool(expected and supplied) and secrets.compare_digest(expected.encode(), supplied.encode())


def create_app(config=None, *, connect=None, sessions=None):
    if os.getenv("ORACLE_PASSWORD"):
        raise RuntimeError("Start Flask without schema-owner credentials. Use .env.web.")
    app = Flask(__name__)
    local_http = os.getenv("SECONDLOOK_LOCAL_HTTP") == "1"
    app.config.from_mapping(
        SECRET_KEY=os.getenv("SECONDLOOK_SECRET_KEY"),
        ORACLE_DSN=os.getenv("ORACLE_DSN"),
        SESSION_COOKIE_SECURE=not local_http,
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Strict",
        SESSION_COOKIE_PATH="/",
        SESSION_COOKIE_NAME="secondlook_csrf_local" if local_http else "__Host-secondlook-csrf",
        LOGIN_COOKIE_NAME="secondlook_session_local" if local_http else "__Host-secondlook",
        MAX_CONTENT_LENGTH=16_384,
        TRUSTED_HOSTS=["127.0.0.1", "localhost"],
    )
    if config:
        app.config.update(config)
    if len(app.config["SECRET_KEY"] or "") < 32 or not app.config["ORACLE_DSN"]:
        raise RuntimeError("Set SECONDLOOK_SECRET_KEY (at least 32 characters) and ORACLE_DSN.")
    connect = oracledb.connect if connect is None else connect
    sessions = LoginSessions() if sessions is None else sessions
    login_slots = BoundedSemaphore(4)
    cookie = app.config["LOGIN_COOKIE_NAME"]

    @app.before_request
    def expire_sessions():
        sessions.reap()

    @app.after_request
    def security_headers(response):
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "no-referrer"
        style_sources = "'self' 'unsafe-inline'"
        login_assets = ""
        if request.endpoint == "login":
            style_sources += " https://fonts.googleapis.com"
            login_assets = "img-src 'self'; font-src https://fonts.gstatic.com; "
        response.headers["Content-Security-Policy"] = (
            f"default-src 'none'; script-src 'self'; style-src {style_sources}; {login_assets}"
            "form-action 'self'; frame-ancestors 'none'; base-uri 'none'"
        )
        return response

    def database_error(error):
        detail = error.args[0] if error.args else None
        code = getattr(detail, "code", None)
        if code in (20101, 20102, 20106, 20108):
            return jsonify(error="Access denied."), 403
        if code in (20103, 20104, 20105, 20107):
            return jsonify(error="The operation was rejected. Check the case state and inputs."), 400
        app.logger.warning("Oracle request failed (%s)", getattr(detail, "full_code", "unknown"))
        return jsonify(error="Oracle is temporarily unavailable."), 503

    def protected(view):
        @wraps(view)
        def wrapped(*args, **kwargs):
            token = request.cookies.get(cookie)
            with sessions.borrow(token) as entry:
                if entry is None:
                    if not request.path.startswith("/api/"):
                        return redirect(url_for("login"))
                    return jsonify(error="Sign in required."), 401
                try:
                    identity = profile(entry.connection)
                except oracledb.Error as error:
                    sessions.revoke(token)
                    return database_error(error)
                try:
                    return view(entry, identity, *args, **kwargs)
                except oracledb.Error as error:
                    return database_error(error)
        return wrapped

    @app.route("/login", methods=["GET", "POST"])
    def login():
        if request.method == "GET":
            session["login_csrf"] = secrets.token_urlsafe(32)
            return render_template("login.html", csrf_token=session["login_csrf"])

        if not csrf_matches(session.pop("login_csrf", None), request.form.get("csrf_token")):
            abort(400)
        username = request.form.get("username", "").strip().upper()
        password = request.form.get("password", "")
        connection = None
        if DEMO_LOGIN.fullmatch(username) and 0 < len(password) <= 256:
            if not login_slots.acquire(blocking=False):
                return jsonify(error="Try signing in again shortly."), 503
            try:
                connection = connect(
                    user=username, password=password, dsn=app.config["ORACLE_DSN"],
                    tcp_connect_timeout=5, retry_count=0,
                )
                connection.call_timeout = 5_000
                identity = profile(connection)
                if identity["role"] not in ROLE_NAMES:
                    close_connection(connection)
                    connection = None
            except oracledb.Error:
                if connection is not None:
                    close_connection(connection)
                connection = None
            finally:
                login_slots.release()

        if connection is None:
            session["login_csrf"] = secrets.token_urlsafe(32)
            return render_template(
                "login.html", csrf_token=session["login_csrf"], error="Sign-in failed."
            ), 401

        sessions.revoke(request.cookies.get(cookie))
        token = sessions.create(connection)
        if token is None:
            close_connection(connection)
            return jsonify(error="Session capacity reached. Try again shortly."), 503
        session.clear()
        response = redirect(url_for("case_list"), code=303)
        response.set_cookie(
            cookie, token, max_age=sessions.lifetime, path="/",
            secure=app.config["SESSION_COOKIE_SECURE"], httponly=True, samesite="Strict",
        )
        return response

    @app.post("/logout")
    def logout():
        token = request.cookies.get(cookie)
        with sessions.borrow(token) as entry:
            if entry is None or not csrf_matches(entry.csrf_token, request.form.get("csrf_token")):
                abort(400)
            sessions.revoke(token)
        session.clear()
        response = redirect(url_for("login"), code=303)
        response.delete_cookie(
            cookie, path="/", secure=app.config["SESSION_COOKIE_SECURE"],
            httponly=True, samesite="Strict",
        )
        return response

    def page_context(entry, identity):
        return dict(identity=identity, role_name=ROLE_NAMES[identity["role"]],
                    csrf_token=entry.csrf_token)

    def scoped_case(connection, case_id):
        rows = cursor_rows(connection, "CASE_DETAILS", [case_id])
        if not rows:
            abort(403)
        return rows[0]

    def operation_error(error, *, creating=False):
        response, status = database_error(error)
        detail = error.args[0] if error.args else None
        code = getattr(detail, "code", None)
        if code == 20103:
            message = ("Choose the original source record ID of an imported NYC violation."
                       if creating else "This case is no longer available.")
        elif code == 20106:
            message = "Your current assignment does not allow this action."
        elif code == 20108:
            message = "The reporting inspector cannot review the same finding."
        elif code in (20104, 20105, 20107):
            # These are SecondLook's authored validation errors. Omit Oracle's stack.
            match = re.match(rf"ORA-{code}: ([^\r\n]+)", getattr(detail, "message", ""))
            message = match.group(1) if match else response.get_json()["error"]
        else:
            message = response.get_json()["error"]
        return status, message

    def detail_page(entry, identity, case_id, error=None, status=200):
        case = scoped_case(entry.connection, case_id)
        actions = available_actions(identity["role"], case)
        choices = {}
        for action, role in (("assign-inspector", "INSPECTOR"), ("assign-reviewer", "REVIEWER")):
            if action in actions:
                choices[action] = [
                    person for person in cursor_rows(entry.connection, "CASE_STAFF_OPTIONS", [role])
                    if action != "assign-reviewer" or person["user_id"] != case["reporter_id"]
                ]
        return render_template(
            "case_detail.html", case=case, actions=actions, action_specs=CASE_ACTIONS,
            decisions=DECISIONS, choices=choices, limits=TEXT_LIMITS, error=error,
            evidence=cursor_rows(entry.connection, "CASE_EVIDENCE", [case_id]),
            history=cursor_rows(entry.connection, "CASE_HISTORY", [case_id]),
            **page_context(entry, identity),
        ), status

    @app.get("/")
    def home():
        return redirect(url_for("case_list"))

    def cases_page(entry, identity, creating=False, error=None, status=200):
        context = page_context(entry, identity)
        try:
            cases = cursor_rows(entry.connection, "LIST_CASE_SUMMARIES")
            owners = cursor_rows(entry.connection, "CASE_STAFF_OPTIONS", ["OWNER"]) if creating else []
        except oracledb.Error as failed:
            response, failure_status = database_error(failed)
            if failure_status != 503:
                return response, failure_status
            return render_template("index.html", unavailable=True, **context), 503
        return render_template(
            "index.html", cases=cases, creating=creating, owners=owners, error=error, **context,
        ), status

    @app.get("/cases")
    @protected
    def case_list(entry, identity):
        creating = identity["role"] == "SUPERVISOR" and request.args.get("new") == "1"
        return cases_page(entry, identity, creating=creating)

    @app.get("/cases/<int:case_id>")
    @protected
    def case_detail(entry, identity, case_id):
        return detail_page(entry, identity, case_id)

    @app.route("/cases/new", methods=["GET", "POST"])
    @protected
    def new_case(entry, identity):
        if identity["role"] != "SUPERVISOR":
            abort(403)
        if request.method == "GET":
            return redirect(url_for("case_list", new=1, _anchor="new-case"))
        if not csrf_matches(entry.csrf_token, request.form.get("csrf_token")):
            abort(400)
        try:
            source_id, owner_id = form_value("source_record_id"), form_value("owner_id")
        except ValueError as invalid:
            return cases_page(entry, identity, True, str(invalid), 400)
        try:
            with entry.connection.cursor() as cursor:
                new_id = cursor.var(int)
                cursor.callproc(API + "OPEN_CASE", [source_id, owner_id, new_id])
                case_id = new_id.getvalue()
            entry.connection.commit()
        except oracledb.Error as failed:
            entry.connection.rollback()
            status, error = operation_error(failed, creating=True)
            return cases_page(entry, identity, True, error, status)
        flash("Demonstration case created.")
        return redirect(url_for("case_detail", case_id=case_id), code=303)

    @app.post("/cases/<int:case_id>/actions/<action>")
    @protected
    def case_action(entry, identity, case_id, action):
        if not csrf_matches(entry.csrf_token, request.form.get("csrf_token")):
            abort(400)
        if action not in CASE_ACTIONS:
            abort(404)
        case = scoped_case(entry.connection, case_id)
        if action not in available_actions(identity["role"], case):
            return detail_page(entry, identity, case_id,
                               "This action is unavailable for your role or the current case status.", 403)
        _, procedure, fields = CASE_ACTIONS[action]
        try:
            parameters = [case_id, *(form_value(field, action) for field in fields)]
        except ValueError as invalid:
            return detail_page(entry, identity, case_id, str(invalid), 400)
        if action in {"assign-inspector", "assign-reviewer"}:
            parameters.append("INSPECTOR" if action == "assign-inspector" else "REVIEWER")
        try:
            with entry.connection.cursor() as cursor:
                cursor.callproc(API + procedure, parameters)
            entry.connection.commit()
        except oracledb.Error as failed:
            entry.connection.rollback()
            status, error = operation_error(failed)
            return detail_page(entry, identity, case_id, error, status)
        flash("Case action saved.")
        return redirect(url_for("case_detail", case_id=case_id), code=303)

    @app.get("/reports")
    @protected
    def reports(entry, identity):
        view = dict(identity=identity, role_name=ROLE_NAMES[identity["role"]],
                    csrf_token=entry.csrf_token)
        try:
            summary = report_data(entry.connection)
            summary.update(report_questions(entry.connection))
        except oracledb.Error as error:
            response, status = database_error(error)
            if status != 503:
                return response, status
            return render_template("reports.html", unavailable=True, **view), 503
        prediction_rows = []
        try:
            prediction_rows = cursor_rows(entry.connection, "REPORT_PREDICTION")
        except oracledb.Error as error:
            response, status = database_error(error)
            if status != 503:
                return response, status
        selected_type = request.args.get("prediction_type", "")
        estimates = {row["type_code"]: row for row in prediction_rows if row["type_code"]}
        return render_template("reports.html", **summary, **view,
                               prediction=prediction_rows[0] if prediction_rows else None,
                               estimates=estimates, selected_type=selected_type)

    @app.route("/ask", methods=["GET", "POST"])
    @protected
    def ask(entry, identity):
        view = dict(identity=identity, role_name=ROLE_NAMES[identity["role"]],
                    csrf_token=entry.csrf_token)
        if request.method == "GET":
            return render_template("ask.html", **view)
        if not csrf_matches(entry.csrf_token, request.form.get("csrf_token")):
            abort(400)
        question = request.form.get("question", "").strip()
        if not 1 <= len(question) <= 240:
            return render_template("ask.html", message="Enter a question of up to 240 characters.",
                                   **view), 400
        view["question"] = question
        try:
            topic = historical_topic(question)
        except OllamaUnavailable:
            return render_template("ask.html", message=(
                "The local AI is unavailable. Make sure Ollama is running and gemma3:1b is installed."
            ), **view), 503
        except InvalidTopicResponse:
            return render_template("ask.html", message=(
                "The local AI could not identify one supported topic. Try asking one historical question at a time."
            ), **view), 502
        if topic == "UNSUPPORTED":
            return render_template("ask.html", message=(
                "This question is outside the historical reports. Ask about totals, buildings, "
                "violation types, boroughs, or key findings."
            ), **view)
        try:
            rows = [] if topic == "HELP" else cursor_rows(entry.connection, "ASK_HISTORICAL", [topic])
        except oracledb.Error as error:
            response, status = database_error(error)
            if status != 503:
                return response, status
            return render_template("ask.html", message="Historical data is temporarily unavailable.",
                                   **view), 503
        answer, lines = historical_answer(topic, rows)
        return render_template("ask.html", answer=answer, lines=lines, **view)

    @app.get("/api/me")
    @protected
    def me(entry, identity):
        return jsonify(**identity, csrf_token=entry.csrf_token)

    @app.get("/api/cases")
    @protected
    def cases(entry, identity):
        return jsonify(cases=cursor_rows(entry.connection, "LIST_CASES"))

    @app.get("/api/cases/<int:case_id>/evidence")
    @protected
    def evidence(entry, identity, case_id):
        return jsonify(evidence=cursor_rows(entry.connection, "CASE_EVIDENCE", [case_id]))

    @app.get("/api/cases/<int:case_id>/history")
    @protected
    def history(entry, identity, case_id):
        return jsonify(history=cursor_rows(entry.connection, "CASE_HISTORY", [case_id]))

    @app.post("/api/cases/<int:case_id>/deadline")
    @protected
    def extend_deadline(entry, identity, case_id):
        if not csrf_matches(entry.csrf_token, request.headers.get("X-CSRF-Token")):
            abort(400)
        body = request.get_json(silent=True)
        if not isinstance(body, dict) or type(body.get("days")) is not int or not isinstance(body.get("reason"), str):
            return jsonify(error="Send a whole number of days and a reason."), 400
        try:
            with entry.connection.cursor() as cursor:
                cursor.callproc(API + "EXTEND_DEADLINE", [case_id, body["days"], body["reason"]])
            entry.connection.commit()
        except oracledb.Error:
            entry.connection.rollback()
            raise
        return "", 204

    return app


if __name__ == "__main__":
    create_app().run(host="127.0.0.1", port=5000, debug=False)
