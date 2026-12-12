"""Flask transport tests with a controlled Oracle driver double."""

from datetime import datetime
import json
import re
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import oracledb

from web.app import create_app
from web.auth import LoginSessions


def oracle_error(code, message=""):
    full_code = f"ORA-{code:05d}"
    return oracledb.DatabaseError(SimpleNamespace(code=code, full_code=full_code, message=f"{full_code}: {message}"))


class Cursor:
    def __init__(self, connection):
        self.connection = connection
        self.description = []
        self.rows = []

    def __enter__(self):
        return self

    def __exit__(self, *error):
        return None

    def var(self, _type, **options):
        return SimpleNamespace(getvalue=lambda: None)

    def callproc(self, name, args):
        self.connection.calls.append((name, args))
        if name.endswith(".SESSION_PROFILE"):
            if not self.connection.active:
                raise oracle_error(20101)
            args[0].getvalue = lambda: self.connection.identity[0]
            args[1].getvalue = lambda: self.connection.identity[1]
        elif name.endswith(".REPORT_ANALYTICS"):
            if self.connection.dashboard_unavailable:
                raise oracle_error(3113)
            args[0].rows = [(5, 5, datetime(2024, 1, 1), datetime(2026, 1, 1))]
            args[1].rows = [("TEST_TYPE", 5)]
            args[2].rows = [("1", 4), ("Unknown", 1)]
            args[3].rows = [(datetime(2024, 1, 1), 1), (datetime(2026, 1, 1), 4)]
        elif name.endswith(".REPORT_PREDICTION"):
            results = args[0]
            results.description = [(field,) for field in (
                "TRAINING_ROWS", "TEST_ROWS", "OVERALL_MAE", "TYPE_MAE", "TYPE_CODE",
                "TYPE_ROWS", "ESTIMATE_DAYS", "SUPPORT_ROWS", "ESTIMATE_METHOD", "MIN_TYPE_ROWS",
            )]
            results.rows = [
                (40, 100, 216.31, 203.41, "TEST_TYPE", 31, 115.5, 31, "TYPE", 20),
                (40, 100, 216.31, 203.41, "RARE", 9, 147.5, 40, "OVERALL", 20),
            ]
        elif name.endswith(".ASK_HISTORICAL"):
            if self.connection.dashboard_unavailable:
                raise oracle_error(3113)
            topic, results = args
            fields, results.rows = {
                "TOTAL": (("LABEL", "AMOUNT"), [("Total", 5)]),
                "BUILDINGS": (("LABEL", "AMOUNT"), [("TEST_BIN", 4)]),
                "TYPES": (("LABEL", "AMOUNT"), [("TEST_TYPE", 5)]),
                "BOROUGH": (("LABEL", "AMOUNT"), [("1", 4)]),
                "FINDINGS": (("METRIC", "LABEL", "AMOUNT", "TOTAL"),
                             [("TYPE", "TEST_TYPE", 5, 5), ("BOROUGH", "1", 4, 5),
                              ("YEAR", "2026", 4, 5)]),
            }[topic]
            results.description = [(field,) for field in fields]
        elif name.endswith(".REPORT_QUESTIONS"):
            args[0].rows = [("TEST_BIN", "12", "Example address", 4)]
            args[1].rows = [(2026, "TEST_TYPE", 4)]
            args[2].rows = [("TEST_SOURCE", datetime(2026, 1, 1), datetime(2026, 1, 11), 10)]
            args[3].rows = [(2, 1)]
            args[4].rows = [(case_id, "AWAITING_OWNER", datetime(2026, 1, 11), "Y")
                            for case_id in self.connection.visible_cases]
            args[5].rows = [(1, 0)]
        elif name.endswith(".LIST_CASE_SUMMARIES"):
            if self.connection.case_list_unavailable:
                raise oracle_error(3113)
            args[0].description = [(col,) for col in (
                "CASE_ID", "STATUS", "OPENED_AT", "RESPONSE_DEADLINE",
                "SOURCE_RECORD_ID", "VIOLATION_TYPE_CODE",
            )]
            args[0].rows = [] if self.connection.empty_cases else [
                (number, self.connection.case_status, datetime(2026, 2, 15), None, "123", "TEST")
                for number in self.connection.visible_cases
            ]
        elif name.endswith(".CASE_DETAILS"):
            if args[0] not in self.connection.visible_cases:
                raise oracle_error(20102)
            fields = {
                "CASE_ID": args[0], "STATUS": self.connection.case_status,
                "OPENED_AT": datetime(2026, 2, 15), "RESPONSE_DEADLINE": datetime(2026, 2, 20),
                "CLOSED_AT": None, "SOURCE_RECORD_ID": "123", "VIOLATION_NUMBER": "V1",
                "VIOLATION_TYPE_CODE": "TEST", "DESCRIPTION": "Oracle case fixture",
                "ISSUE_DATE": datetime(2026, 1, 10), "HOUSE_NUMBER": None, "STREET": None,
                "BOROUGH": None, "NYC_BIN": None, "INSPECTOR_NAME": None, "REVIEWER_NAME": None,
                "HAS_FINDING": self.connection.has_finding, "IS_REPORTER": self.connection.is_reporter,
                "REPORTER_ID": None,
            }
            args[1].description = [(col,) for col in fields]
            args[1].rows = [tuple(fields.values())]
        elif name.endswith(".CASE_STAFF_OPTIONS"):
            if self.connection.identity[1] != "SUPERVISOR":
                raise oracle_error(20102)
            args[1].description = [("USER_ID",), ("FULL_NAME",)]
            args[1].rows = [(5, "Demo option")]
        elif name.endswith(".CASE_HISTORY"):
            args[1].description = [("ACTION_NAME",)]
            args[1].rows = []
        elif name.endswith((".RESPOND_AS_OWNER", ".ADD_OWNER_EVIDENCE", ".REPORT_CORRECTION",
                            ".RECORD_FINDING", ".VERIFY_FINDING", ".VERIFY_CORRECTION",
                            ".REVIEW_DISPUTE", ".ASSIGN_STAFF", ".OPEN_CASE")):
            if self.connection.reject_action:
                raise self.connection.reject_action
            if name.endswith(".OPEN_CASE"):
                args[-1].getvalue = lambda: 21
        elif name.endswith(".LIST_CASES"):
            if self.connection.case_rows is None:
                args[0].description = [("CASE_ID",)]
                args[0].rows = [(100,)] if self.connection.identity[0] == 1 else [(200,)]
            else:
                args[0].description = [(field,) for field in (
                    "CASE_ID", "STATUS", "OPENED_AT", "RESPONSE_DEADLINE", "CLOSED_AT",
                )]
                args[0].rows = self.connection.case_rows
        elif name.endswith(".CASE_EVIDENCE"):
            if args[0] in self.connection.visible_cases:
                args[1].description = [("EVIDENCE_ID",)]
                args[1].rows = []
                return
            if args[0] != 100 or self.connection.identity[0] != 1:
                raise oracle_error(20102)
            args[1].description = [("EVIDENCE_ID",)]
            args[1].rows = [(99,)]
        elif name.endswith(".EXTEND_DEADLINE"):
            if self.connection.identity[1] != "SUPERVISOR":
                raise oracle_error(20102)
            if not args[2].strip():
                raise oracle_error(20105)
        else:
            raise AssertionError(f"Unexpected package call: {name}")

    def fetchall(self):
        return self.rows

    def __iter__(self):
        return iter(self.rows)


class Connection:
    def __init__(self, identity, active=True):
        self.identity = identity
        self.active = active
        self.calls = []
        self.case_rows = None
        self.dashboard_unavailable = False
        self.case_list_unavailable = False
        self.empty_cases = False
        self.visible_cases = (21,) if identity[0] == 1 else (22,) if identity[0] == 2 else (21, 22)
        self.case_status = "AWAITING_OWNER"
        self.has_finding = True
        self.is_reporter = False
        self.reject_action = False
        self.closed = False
        self.commits = 0
        self.rollbacks = 0

    def cursor(self):
        if self.closed:
            raise AssertionError("Used a closed connection")
        return Cursor(self)

    def close(self):
        self.closed = True

    def commit(self):
        self.commits += 1

    def rollback(self):
        self.rollbacks += 1


class AuthTests(unittest.TestCase):
    base = "https://localhost"
    cookie = "__Host-secondlook"

    def setUp(self):
        self.clock = 0
        self.connections = {}
        self.attempts = []
        self.app = create_app(
            {"TESTING": True, "SECRET_KEY": "test-value-only" * 4, "ORACLE_DSN": "test"},
            connect=self.connect, sessions=LoginSessions(lifetime=60, clock=lambda: self.clock),
        )
        self.client = self.app.test_client()

    def connect(self, *, user, password, **settings):
        self.attempts.append(user)
        identities = {
            "SL_DEMO_OWNER": (1, "OWNER"),
            "SL_DEMO_OWNER_B": (2, "OWNER"),
            "SL_DEMO_SUP": (3, "SUPERVISOR"),
            "SL_DEMO_INACTIVE": (4, "INSPECTOR"),
            "SL_DEMO_INSP": (5, "INSPECTOR"),
            "SL_DEMO_REVIEW": (6, "REVIEWER"),
        }
        if user not in identities or password != "fixture-only":
            raise oracle_error(1017)
        connection = Connection(identities[user], active=user != "SL_DEMO_INACTIVE")
        self.connections[user] = connection
        return connection

    def login(self, username="SL_DEMO_OWNER", password="fixture-only", client=None, **extra):
        client = self.client if client is None else client
        page = client.get("/login", base_url=self.base)
        csrf = re.search(rb'name="csrf_token" value="([^"]+)"', page.data).group(1).decode()
        return client.post(
            "/login", base_url=self.base,
            data={"username": username, "password": password, "csrf_token": csrf, **extra},
        )

    def me(self):
        return self.client.get("/api/me", base_url=self.base)

    def test_valid_login_cookie_and_no_client_role_override(self):
        self.assertEqual(self.me().status_code, 401)
        response = self.login(role="SUPERVISOR", user_id="3")
        self.assertEqual(response.status_code, 303)
        cookie = next(value for value in response.headers.getlist("Set-Cookie") if value.startswith(self.cookie))
        for attribute in ("Secure", "HttpOnly", "SameSite=Strict", "Path=/"):
            self.assertIn(attribute, cookie)
        profile = self.client.get("/api/me?role=SUPERVISOR", base_url=self.base,
                                  headers={"X-User-Id": "3", "X-Role": "SUPERVISOR"})
        self.assertEqual((profile.json["user_id"], profile.json["role"]), (1, "OWNER"))
        self.assertEqual(profile.headers["Cache-Control"], "no-store")
        self.assertEqual(response.headers["Location"], "/cases")
        self.assertIn(b"Cases", self.client.get("/cases", base_url=self.base).data)

    def test_reject_invalid_password_missing_csrf_and_schema_owner(self):
        self.assertEqual(self.client.post("/login", base_url=self.base, data={}).status_code, 400)
        self.assertEqual(self.login(password="wrong").status_code, 401)
        self.assertEqual(self.login(username="SECONDLOOK").status_code, 401)
        self.assertEqual(self.login(username="' OR 1=1").status_code, 401)
        self.assertEqual(self.attempts, ["SL_DEMO_OWNER"])
        self.assertEqual(self.me().status_code, 401)

    def test_inactive_at_login_and_deactivated_session(self):
        self.assertEqual(self.login(username="SL_DEMO_INACTIVE").status_code, 401)
        self.assertTrue(self.connections["SL_DEMO_INACTIVE"].closed)
        self.assertEqual(self.login().status_code, 303)
        connection = self.connections["SL_DEMO_OWNER"]
        connection.active = False
        self.assertEqual(self.me().status_code, 403)
        self.assertTrue(connection.closed)
        self.assertEqual(self.me().status_code, 401)

    def test_rotation_logout_replay_and_expiry(self):
        self.login()
        old = self.client.get_cookie(self.cookie, domain="localhost").value
        self.login()
        current = self.client.get_cookie(self.cookie, domain="localhost").value
        self.assertNotEqual(old, current)
        replay = self.app.test_client()
        replay.set_cookie(self.cookie, old, domain="localhost")
        self.assertEqual(replay.get("/api/me", base_url=self.base).status_code, 401)
        csrf = self.me().json["csrf_token"]
        self.assertEqual(self.client.post("/logout", base_url=self.base).status_code, 400)
        self.assertEqual(self.client.post("/logout", base_url=self.base,
                                          data={"csrf_token": csrf}).status_code, 303)
        replay.set_cookie(self.cookie, current, domain="localhost")
        self.assertEqual(replay.get("/api/me", base_url=self.base).status_code, 401)
        self.login()
        self.clock = 61
        self.assertEqual(self.me().status_code, 401)
        self.assertTrue(self.connections["SL_DEMO_OWNER"].closed)

    def test_separate_sessions_forward_scoped_reads_to_oracle(self):
        self.login()
        other = self.app.test_client()
        self.login("SL_DEMO_OWNER_B", client=other)
        self.assertEqual(self.client.get("/api/cases", base_url=self.base).json, {"cases": [{"case_id": 100}]})
        self.assertEqual(other.get("/api/cases", base_url=self.base).json, {"cases": [{"case_id": 200}]})
        self.assertEqual(self.client.get("/api/cases/100/evidence", base_url=self.base).status_code, 200)
        self.assertEqual(other.get("/api/cases/100/evidence", base_url=self.base).status_code, 403)


    def test_case_pages_and_owner_isolation(self):
        for login in ("SL_DEMO_OWNER", "SL_DEMO_OWNER_B", "SL_DEMO_INSP",
                      "SL_DEMO_REVIEW", "SL_DEMO_SUP"):
            with self.subTest(login=login):
                self.assertEqual(self.login(login).status_code, 303)
                listing = self.client.get("/cases?role=SUPERVISOR", base_url=self.base)
                self.assertEqual(listing.status_code, 200)
                self.assertEqual(b"New Case" in listing.data, login == "SL_DEMO_SUP")
                for case_id in (21, 22):
                    allowed = case_id in self.connections[login].visible_cases
                    self.assertEqual(f'href="/cases/{case_id}"'.encode() in listing.data, allowed)
                    response = self.client.get(f"/cases/{case_id}", base_url=self.base)
                    self.assertEqual(response.status_code, 200 if allowed else 403)
                    if allowed:
                        self.assertIn(b"Oracle case fixture", response.data)

    def test_case_forms_map_to_existing_oracle_procedures(self):
        scenarios = (
            ("SL_DEMO_OWNER", "AWAITING_OWNER", True, "respond", {"decision": "DISPUTE", "reason": "Details"}, "RESPOND_AS_OWNER", ["DISPUTE", "Details"]),
            ("SL_DEMO_OWNER", "AWAITING_OWNER", True, "evidence", {"evidence_type": "NOTE", "file_reference": "demo/reference"}, "ADD_OWNER_EVIDENCE", ["NOTE", "demo/reference", None]),
            ("SL_DEMO_OWNER", "CORRECTION_REQUIRED", True, "report-correction", {"description": "Work done"}, "REPORT_CORRECTION", ["Work done"]),
            ("SL_DEMO_INSP", "ASSIGNED", False, "record-finding", {"reason": "Observed"}, "RECORD_FINDING", ["Observed"]),
            ("SL_DEMO_INSP", "ASSIGNED", True, "verify-finding", {"decision": "SUPPORTED", "reason": "Checked"}, "VERIFY_FINDING", ["SUPPORTED", "Checked"]),
            ("SL_DEMO_INSP", "VERIFICATION_PENDING", True, "verify-correction", {"decision": "VERIFIED", "reason": "Checked"}, "VERIFY_CORRECTION", ["VERIFIED", "Checked"]),
            ("SL_DEMO_REVIEW", "UNDER_REVIEW", True, "review", {"decision": "MORE_EVIDENCE", "reason": "Recheck"}, "REVIEW_DISPUTE", ["MORE_EVIDENCE", "Recheck"]),
            ("SL_DEMO_SUP", "UNDER_REVIEW", True, "assign-inspector", {"staff_id": "5"}, "ASSIGN_STAFF", [5, "INSPECTOR"]),
            ("SL_DEMO_SUP", "UNDER_REVIEW", True, "assign-reviewer", {"staff_id": "5"}, "ASSIGN_STAFF", [5, "REVIEWER"]),
            ("SL_DEMO_SUP", "AWAITING_OWNER", True, "extend-deadline", {"days": "3", "reason": "Needed"}, "EXTEND_DEADLINE", [3, "Needed"]),
        )
        for login, status, has_finding, action, fields, procedure, args in scenarios:
            with self.subTest(action=action):
                self.login(login)
                connection = self.connections[login]
                connection.case_status, connection.has_finding = status, has_finding
                endpoint = f"/cases/21/actions/{action}"
                self.assertIn(endpoint.encode(), self.client.get("/cases/21", base_url=self.base).data)
                token = self.me().json["csrf_token"]
                response = self.client.post(endpoint, base_url=self.base,
                                            data={**fields, "csrf_token": token})
                self.assertEqual(response.status_code, 303)
                self.assertEqual(connection.calls[-1], ("SECONDLOOK.SL_CASE_API." + procedure, [21, *args]))
                self.assertEqual(connection.commits, 1)

    def test_case_action_denials_and_rollback(self):
        self.login()
        connection = self.connections["SL_DEMO_OWNER"]
        token = self.me().json["csrf_token"]
        data = {"csrf_token": token, "decision": "DISPUTE", "reason": "Details"}
        self.assertEqual(self.client.post("/cases/21/actions/respond", base_url=self.base).status_code, 400)
        self.assertEqual(self.client.post("/cases/22/actions/respond", base_url=self.base, data=data).status_code, 403)
        self.assertEqual(self.client.post("/cases/21/actions/review", base_url=self.base, data=data).status_code, 403)
        self.assertEqual(self.client.get("/cases/new", base_url=self.base).status_code, 403)
        self.assertEqual(self.client.post("/cases/21/actions/respond", base_url=self.base,
                                         data={**data, "decision": "WITHDRAW"}).status_code, 400)
        connection.reject_action = oracle_error(20104, "This action requires case status AWAITING_OWNER.\nORA-06512: internal stack")
        rejected = self.client.post("/cases/21/actions/respond", base_url=self.base, data=data)
        self.assertEqual(rejected.status_code, 400)
        self.assertIn(b"This action requires case status AWAITING_OWNER.", rejected.data)
        self.assertNotIn(b"ORA-06512", rejected.data)
        self.assertEqual((connection.commits, connection.rollbacks), (0, 1))

    def test_supervisor_new_case_uses_oracle_and_redirects_to_detail(self):
        self.login("SL_DEMO_SUP")
        legacy = self.client.get("/cases/new", base_url=self.base)
        self.assertEqual((legacy.status_code, legacy.headers["Location"]), (302, "/cases?new=1#new-case"))
        listing = self.client.get("/cases?new=1", base_url=self.base)
        self.assertIn(b"NYC source record ID", listing.data)
        self.assertIn(b"Cases table", listing.data)
        response = self.client.post("/cases/new", base_url=self.base, data={
            "csrf_token": self.me().json["csrf_token"], "source_record_id": "00123", "owner_id": "5",
        })
        self.assertEqual((response.status_code, response.headers["Location"]), (303, "/cases/21"))
        connection = self.connections["SL_DEMO_SUP"]
        self.assertEqual(connection.calls[-1][1][:2], ["00123", 5])
        self.assertEqual(connection.commits, 1)
        page = self.client.get("/cases/21", base_url=self.base)
        self.assertIn(b"Demonstration case created.", page.data)
        self.assertNotIn(b"Demonstration case created.", self.client.get("/cases/21", base_url=self.base).data)

    def test_new_case_reports_duplicate_without_leaving_cases(self):
        self.login("SL_DEMO_SUP")
        connection = self.connections["SL_DEMO_SUP"]
        connection.reject_action = oracle_error(20107, "That violation already has an active case.")
        result = self.client.post("/cases/new", base_url=self.base, data={
            "csrf_token": self.me().json["csrf_token"], "source_record_id": "00123", "owner_id": "5",
        })
        self.assertEqual(result.status_code, 400)
        self.assertIn(b"That violation already has an active case.", result.data)
        self.assertIn(b'value="00123"', result.data)
        self.assertIn(b"Cases table", result.data)
        self.assertEqual((connection.commits, connection.rollbacks), (0, 1))

    def test_closed_cases_and_reporting_inspector_have_no_decision_action(self):
        self.login("SL_DEMO_REVIEW")
        connection = self.connections["SL_DEMO_REVIEW"]
        token = self.me().json["csrf_token"]
        for status, is_reporter in (("UNDER_REVIEW", True), ("RESOLVED", False)):
            with self.subTest(status=status, is_reporter=is_reporter):
                connection.case_status, connection.is_reporter = status, is_reporter
                self.assertNotIn(b"/actions/review", self.client.get("/cases/21", base_url=self.base).data)
                result = self.client.post("/cases/21/actions/review", base_url=self.base,
                                          data={"csrf_token": token, "decision": "CONFIRM", "reason": "Reviewed"})
                self.assertEqual(result.status_code, 403)
                self.assertIn(b"current case status", result.data)
        self.assertFalse(any(name.endswith(".REVIEW_DISPUTE") for name, _ in connection.calls))

    def test_cases_empty_and_unavailable_states(self):
        self.login()
        connection = self.connections["SL_DEMO_OWNER"]
        connection.empty_cases = True
        self.assertIn(b"No cases are available", self.client.get("/cases", base_url=self.base).data)
        connection.case_list_unavailable = True
        with self.assertLogs(self.app.logger, level="WARNING"):
            response = self.client.get("/cases", base_url=self.base)
        self.assertEqual(response.status_code, 503)
        self.assertIn(b"Cases are unavailable", response.data)

    def test_reports_remain_available_only_after_sign_in(self):
        self.assertEqual(self.client.get("/reports", base_url=self.base).status_code, 302)
        self.login()
        report = self.client.get("/reports", base_url=self.base)
        self.assertEqual(report.status_code, 200)
        for label in (b"Violations by Type", b"Violations by Borough",
                      b"TEST_TYPE", b"Manhattan", b"Unknown", b"80.0%",
                      b"Questions Answered", b"216.31 days", b"203.41 days",
                      b"The violation-type median had the lower historical error",
                      b"Which properties have the most recorded building violations?",
                      b"TEST_BIN", b"TEST_SOURCE", b"2026-01-11", b"Awaiting owner",
                      b"withdrawn after a review decision"):
            self.assertIn(label, report.data)
        self.assertIn(b'href="/cases/21"', report.data)
        self.assertNotIn(b'href="/cases/22"', report.data)
        self.assertEqual(report.data.count(b'<details class="card report-coverage">'), 5)
        self.assertEqual(report.data.count(b'<ul class="chart-list report-bars"'), 2)
        for label in (b"Violations Over Time", b"Annual coverage", b"Monthly coverage"):
            self.assertNotIn(label, report.data)

    def test_reports_use_each_active_session_and_handle_unavailable_data(self):
        for username in ("SL_DEMO_OWNER", "SL_DEMO_OWNER_B", "SL_DEMO_INSP",
                         "SL_DEMO_REVIEW", "SL_DEMO_SUP"):
            with self.subTest(username=username):
                client = self.app.test_client()
                self.assertEqual(self.login(username, client=client).status_code, 303)
                report = client.get("/reports", base_url=self.base)
                self.assertEqual(report.status_code, 200)
                connection = self.connections[username]
                self.assertTrue(connection.calls[-3][0].endswith(".REPORT_ANALYTICS"))
                self.assertTrue(connection.calls[-2][0].endswith(".REPORT_QUESTIONS"))
                self.assertTrue(connection.calls[-1][0].endswith(".REPORT_PREDICTION"))
                self.assertNotIn(b"Oracle case fixture", report.data)
        connection.dashboard_unavailable = True
        with self.assertLogs(self.app.logger, level="WARNING"):
            report = client.get("/reports", base_url=self.base)
        self.assertEqual(report.status_code, 503)
        self.assertIn(b"Reports are unavailable", report.data)

    def test_prediction_estimates_use_oracle_support_counts_and_fallback(self):
        self.login()
        for kind, expected in (
            ("TEST_TYPE", (b"115.5 estimated days", b"31 supporting training records",
                           b"Violation-type median.")),
            ("RARE", (b"147.5 estimated days", b"40 supporting training records",
                      b"Overall median fallback. This type has 9 training records.")),
            ("UNKNOWN", (b"A historical estimate is unavailable for the selected type.",)),
        ):
            with self.subTest(kind=kind):
                page = self.client.get("/reports", base_url=self.base,
                                       query_string={"prediction_type": kind})
                self.assertEqual(page.status_code, 200)
                for text in expected:
                    self.assertIn(text, page.data)
        connection = self.connections["SL_DEMO_OWNER"]
        self.assertEqual(connection.commits, 0)

    def post_ask_with_model(self, client, question, token, model_content, model_question=None):
        with patch("web.historical_qa.HTTPConnection") as transport:
            connection = transport.return_value
            response = connection.getresponse.return_value.__enter__.return_value
            response.status = 200
            response.read.return_value = json.dumps({
                "done": True, "done_reason": "stop", "message": {"content": model_content},
            }).encode()
            page = client.post("/ask", base_url=self.base,
                               data={"question": question, "csrf_token": token})
            transport.assert_called_once_with("127.0.0.1", 11434, timeout=120)
            method, path, payload, _headers = connection.request.call_args.args
            self.assertEqual((method, path), ("POST", "/api/chat"))
            body = json.loads(payload)
            self.assertEqual(body["model"], "gemma3:1b")
            self.assertEqual(body["messages"][1], {"role": "user", "content": model_question or question})
            self.assertFalse(body["stream"])
            self.assertFalse(body["format"]["additionalProperties"])
            connection.close.assert_called_once()
            return page

    def test_ask_answer_variations_use_only_fixed_oracle_topics(self):
        self.login()
        token = self.me().json["csrf_token"]
        questions = (
            ("How many historical violations are recorded?", "TOTAL", b"5 violations"),
            ("Please tell me the total number of imported violations.", "TOTAL", b"5 violations"),
            ("Which properties have the most violations?", "BUILDINGS", b"TEST_BIN"),
            ("Show me the top buildings by violation count.", "BUILDINGS", b"TEST_BIN"),
            ("Which violation types are most frequent?", "TYPES", b"TEST_TYPE"),
            ("What are the most common violation types?", "TYPES", b"TEST_TYPE"),
            ("Which borough has the highest number of recorded violations?", "BOROUGH", b"Manhattan"),
            ("Which area of New York City has the highest number of building violations?", "BOROUGH", b"Manhattan"),
            ("What part of NYC tops the list by recorded violations?", "BOROUGH", b"Manhattan"),
            ("Could you tell me the borough with the most violations?", "BOROUGH", b"Manhattan"),
            ("What are the three main findings?", "FINDINGS", b"80.0%"),
        )
        connection = self.connections["SL_DEMO_OWNER"]
        equivalent_borough_questions = {
            "Which area of New York City has the highest number of building violations?",
            "What part of NYC tops the list by recorded violations?",
        }
        for question, topic, expected in questions:
            with self.subTest(question=question):
                report = self.post_ask_with_model(
                    self.client, question, token, json.dumps({"topic": topic}),
                    model_question="Which borough has the most violations?"
                    if question in equivalent_borough_questions else None,
                )
                self.assertEqual(report.status_code, 200)
                self.assertIn(expected, report.data)
                name, args = connection.calls[-1]
                self.assertTrue(name.endswith(".ASK_HISTORICAL"))
                self.assertEqual(args[0], topic)
        self.assertEqual(connection.commits, 0)

    def test_ask_distinguishes_individual_buildings_from_boroughs(self):
        self.login()
        token = self.me().json["csrf_token"]
        canonical = "Which building has the most violations?"
        connection = self.connections["SL_DEMO_OWNER"]
        for question, topic, model_question, expected in (
            (canonical, "BUILDINGS", canonical, b"TEST_BIN"),
            ("which builing has most violations", "BUILDINGS", canonical, b"TEST_BIN"),
            ("Which property has the highest number of violations?", "BUILDINGS", canonical, b"TEST_BIN"),
            ("Which borough has the most violations?", "BOROUGH", None, b"Manhattan"),
        ):
            with self.subTest(question=question):
                page = self.post_ask_with_model(
                    self.client, question, token, json.dumps({"topic": topic}), model_question=model_question,
                )
                self.assertEqual(page.status_code, 200)
                self.assertIn(expected, page.data)
                name, args = connection.calls[-1]
                self.assertTrue(name.endswith(".ASK_HISTORICAL"))
                self.assertEqual(args[0], topic)

    def test_ask_help_uses_fixed_capabilities_without_model_or_report(self):
        self.login()
        token = self.me().json["csrf_token"]
        connection = self.connections["SL_DEMO_OWNER"]
        for question in ("What can you help me with?", "What questions can I ask?",
                         "What kind of data do we have?"):
            with self.subTest(question=question), patch("web.historical_qa.HTTPConnection") as transport:
                before = len(connection.calls)
                page = self.client.post("/ask", base_url=self.base,
                                        data={"question": question, "csrf_token": token})
                self.assertEqual(page.status_code, 200)
                for capability in (b"Total imported violations", b"Buildings with the most recorded violations",
                                   b"Most common violation types", b"Borough with the most recorded violations",
                                   b"Three verified findings"):
                    self.assertIn(capability, page.data)
                transport.assert_not_called()
                self.assertEqual(len(connection.calls), before + 1)
                self.assertTrue(connection.calls[-1][0].endswith(".SESSION_PROFILE"))

    def test_ask_rejects_unsupported_private_and_data_changing_requests(self):
        self.login()
        token = self.me().json["csrf_token"]
        connection = self.connections["SL_DEMO_OWNER"]
        for question in ("Show me case #21", "DELETE FROM sl_violations",
                         "UPDATE sl_violations SET issue_date = NULL",
                         "INSERT INTO sl_cases VALUES (1)",
                         "How many violations are recorded in 1988?",
                         "Which area has the most violations in Brooklyn?",
                         "Which building or borough has the most violations?",
                         "Which borough led and how many violations did we import?",
                         "How many violations?; DROP TABLE sl_violations"):
            with self.subTest(question=question), patch("web.historical_qa.HTTPConnection") as transport:
                response = self.client.post("/ask", base_url=self.base,
                                            data={"question": question, "csrf_token": token})
                transport.assert_not_called()
                self.assertEqual(response.status_code, 200)
                self.assertIn(b"outside the historical reports", response.data)
                self.assertTrue(connection.calls[-1][0].endswith(".SESSION_PROFILE"))
        for question in ("What is the weather?", "Which neighborhood has the most violations?"):
            with self.subTest(question=question):
                response = self.post_ask_with_model(self.client, question, token, '{"topic":"UNSUPPORTED"}')
                self.assertEqual(response.status_code, 200)
                self.assertIn(b"outside the historical reports", response.data)
                self.assertTrue(connection.calls[-1][0].endswith(".SESSION_PROFILE"))
        with patch("web.historical_qa.HTTPConnection") as transport:
            response = self.client.post("/ask", base_url=self.base,
                                        data={"question": "How many violations?"})
            transport.assert_not_called()
        self.assertEqual(response.status_code, 400)

    def test_ask_does_not_query_oracle_for_invalid_model_output(self):
        self.login()
        token = self.me().json["csrf_token"]
        for output in ('TOTAL', '{"topic":"CASES"}', '{"topic":"HELP"}', '{"topic":["TOTAL","TYPES"]}',
                       '{"topic":"TOTAL","number":99999}',
                       '{"topic":"TOTAL","topic":"TYPES"}'):
            with self.subTest(output=output):
                response = self.post_ask_with_model(self.client, "How many violations?", token, output)
                self.assertEqual(response.status_code, 502)
                self.assertIn(b"could not identify one supported topic", response.data)
                self.assertTrue(self.connections["SL_DEMO_OWNER"].calls[-1][0].endswith(".SESSION_PROFILE"))

    def test_ask_reports_ollama_connection_failure_without_fallback(self):
        self.login()
        token = self.me().json["csrf_token"]
        with patch("web.historical_qa.HTTPConnection") as transport:
            transport.return_value.request.side_effect = ConnectionRefusedError()
            response = self.client.post("/ask", base_url=self.base,
                                        data={"question": "How many violations?", "csrf_token": token})
        self.assertEqual(response.status_code, 503)
        self.assertIn(b"The local AI is unavailable", response.data)
        self.assertTrue(self.connections["SL_DEMO_OWNER"].calls[-1][0].endswith(".SESSION_PROFILE"))

    def test_ask_access_expiry_and_unavailable_data(self):
        self.assertEqual(self.client.get("/ask", base_url=self.base).status_code, 302)
        inactive = self.app.test_client()
        self.login("SL_DEMO_INACTIVE", client=inactive)
        self.assertEqual(inactive.get("/ask", base_url=self.base).status_code, 302)
        with patch("web.historical_qa.HTTPConnection") as transport:
            self.assertEqual(inactive.post("/ask", base_url=self.base,
                                           data={"question": "How many violations?"}).status_code, 302)
            transport.assert_not_called()
        for username in ("SL_DEMO_OWNER", "SL_DEMO_INSP", "SL_DEMO_REVIEW", "SL_DEMO_SUP"):
            client = self.app.test_client()
            self.assertEqual(self.login(username, client=client).status_code, 303)
            self.assertEqual(client.get("/ask", base_url=self.base).status_code, 200)
        token = client.get("/api/me", base_url=self.base).json["csrf_token"]
        self.connections["SL_DEMO_SUP"].dashboard_unavailable = True
        with self.assertLogs(self.app.logger, level="WARNING"):
            response = self.post_ask_with_model(client, "How many violations?", token, '{"topic":"TOTAL"}')
        self.assertEqual(response.status_code, 503)
        self.assertIn(b"temporarily unavailable", response.data)
        self.clock = 61
        self.assertEqual(client.get("/ask", base_url=self.base).status_code, 302)

    def test_deadline_csrf_and_database_denial(self):
        self.login()
        body = {"days": 2, "reason": "Test reason", "role": "SUPERVISOR"}
        endpoint = "/api/cases/100/deadline"
        self.assertEqual(self.client.post(endpoint, base_url=self.base, json=body).status_code, 400)
        token = self.me().json["csrf_token"]
        self.assertEqual(self.client.post(endpoint, base_url=self.base, json=body,
                                          headers={"X-CSRF-Token": token}).status_code, 403)
        self.assertEqual(self.connections["SL_DEMO_OWNER"].rollbacks, 1)
        self.login("SL_DEMO_SUP")
        token = self.me().json["csrf_token"]
        self.assertEqual(self.client.post(endpoint, base_url=self.base, json=body,
                                          headers={"X-CSRF-Token": token}).status_code, 204)
        self.assertEqual(self.connections["SL_DEMO_SUP"].commits, 1)


if __name__ == "__main__":
    unittest.main()
