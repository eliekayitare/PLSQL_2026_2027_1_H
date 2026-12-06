import sys
import unittest
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from pathlib import Path
from unittest.mock import patch


PROJECT_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PROJECT_DIR / "scripts"))

import ask_system


class FakeCursor:
    def __init__(self, rows=None, row=None):
        self.rows = rows or []
        self.row = row
        self.sql = ""
        self.binds = {}

    def execute(self, sql, **binds):
        self.sql = sql
        self.binds = binds

    def fetchall(self):
        return self.rows

    def fetchone(self):
        return self.row


class SequencedCursor:
    def __init__(self, results):
        self.results = iter(results)
        self.sql_statements = []

    def execute(self, sql, **binds):
        self.sql_statements.append(sql)
        self.result = next(self.results)

    def fetchall(self):
        return self.result

    def fetchone(self):
        return self.result


class AskSystemTests(unittest.TestCase):
    def test_capabilities_question_works_without_ollama_or_database(self):
        with patch.object(
            ask_system.urllib.request,
            "urlopen",
            side_effect=AssertionError("Ollama should not be called"),
        ):
            result = ask_system.classify_question("What can I ask?")

        answer = ask_system.format_answer(result["intent"], None)

        self.assertEqual(result["intent"], "capabilities")
        self.assertIn("latest stored Lake Burera telemetry", answer)
        self.assertIn("cannot determine power-generation feasibility", answer)

    def test_ollama_timeout_returns_an_actionable_error(self):
        with patch.object(
            ask_system.urllib.request,
            "urlopen",
            side_effect=TimeoutError,
        ):
            with self.assertRaisesRegex(RuntimeError, "did not respond within"):
                ask_system.classify_question("What is the latest water level?")

    def test_import_quality_questions_route_to_specific_intents(self):
        examples = (
            ("Why were records rejected?", "rejection_reasons"),
            ("Which records were rejected in the latest import?", "rejected_records"),
            ("When was the latest import?", "latest_import"),
            ("Are there monitoring gaps in telemetry?", "monitoring_gaps"),
            ("What is the latest stored water level?", "current_conditions"),
            ("How do the saved monthly forecasts compare?", "forecast_comparison"),
            ("What are the current alert thresholds?", "risk_status"),
            ("How long do prolonged low-water periods last?", "threshold_periods"),
            ("When were sustained high-water periods recorded?", "threshold_periods"),
            ("How many alerts are open versus resolved?", "alert_summary"),
            ("How many low-water alerts are open or resolved?", "alert_summary"),
            ("Do forecasts cross an alert threshold?", "forecast_threshold_check"),
            ("Give me an operational planning summary.", "operations_brief"),
        )

        for question, expected_intent in examples:
            with self.subTest(question=question):
                result = ask_system.refine_intent(question, {"intent": "unsupported"})
                self.assertEqual(result["intent"], expected_intent)

    def test_power_feasibility_stays_unsupported(self):
        questions = (
            "Do the forecasts show enough water for power generation?",
            "What is the safe engineering operating limit?",
            "What is the water level at Lake Kivu?",
            "What is the latest reading at station 123?",
        )
        for question in questions:
            with self.subTest(question=question):
                result = ask_system.refine_intent(
                    question,
                    {"intent": "forecast_threshold_check"},
                )
                self.assertEqual(result["intent"], "unsupported")

        supported_station = ask_system.refine_intent(
            "What is the latest reading at station 294702?",
            {"intent": "current_conditions"},
        )
        self.assertEqual(supported_station["intent"], "current_conditions")

    def test_rejection_reason_query_uses_read_only_reporting_view(self):
        cursor = FakeCursor(
            rows=[("TELEMETRY", "Missing water level value", 12, 1)]
        )

        rows = ask_system.query_view(cursor, "rejection_reasons")
        answer = ask_system.format_answer("rejection_reasons", rows)

        self.assertIn("V_REJECTED_RECORD_DETAILS", cursor.sql)
        self.assertIn("GROUP BY source_type, rejection_reason", cursor.sql)
        self.assertIn("12 records across 1 batch", answer)
        self.assertIn("Missing water level value", answer)

    def test_rejected_record_query_limits_latest_batch_and_reports_source_rows(self):
        cursor = FakeCursor(
            rows=[
                (17, "telemetry.csv", "TELEMETRY", 42, "Missing water level value")
            ]
        )

        rows = ask_system.query_view(cursor, "rejected_records")
        answer = ask_system.format_answer("rejected_records", rows)

        self.assertIn("V_IMPORT_QUALITY", cursor.sql)
        self.assertIn("V_REJECTED_RECORD_DETAILS", cursor.sql)
        self.assertIn("record_rank <= 20", cursor.sql)
        self.assertIn("batch 17, telemetry.csv", answer)
        self.assertIn("Source row 42", answer)

    def test_latest_import_query_and_answer_include_batch_status_and_totals(self):
        cursor = FakeCursor(
            row=(
                17,
                "telemetry.csv",
                "TELEMETRY",
                "COMPLETED",
                100,
                80,
                20,
                12,
                0,
                datetime(2026, 9, 1, 10),
                datetime(2026, 9, 1, 11),
            )
        )

        row = ask_system.query_view(cursor, "latest_import")
        answer = ask_system.format_answer("latest_import", row)

        self.assertIn("FROM V_IMPORT_QUALITY", cursor.sql)
        self.assertIn("FETCH FIRST 1 ROWS ONLY", cursor.sql)
        self.assertIn("latest import is batch 17", answer)
        self.assertIn("12 missing-value records", answer)
        self.assertIn("80 accepted", answer)

    def test_monitoring_gaps_use_staged_timestamps_and_separate_rejections(self):
        source_timezone = timezone(timedelta(hours=2))
        cursor = FakeCursor(
            row=(
                100,
                datetime(2026, 9, 1, 0, tzinfo=source_timezone),
                datetime(2026, 9, 3, 0, tzinfo=source_timezone),
                2,
                Decimal("45"),
                datetime(2026, 9, 2, 10, tzinfo=source_timezone),
                datetime(2026, 9, 2, 10, 45, tzinfo=source_timezone),
                12,
            )
        )

        result = ask_system.query_view(cursor, "monitoring_gaps")
        answer = ask_system.format_answer("monitoring_gaps", result)

        self.assertIn("V_TELEMETRY_STAGED_TIMESTAMPS", cursor.sql)
        self.assertIn("V_IMPORT_QUALITY", cursor.sql)
        self.assertEqual(
            cursor.binds["cadence_minutes"],
            ask_system.TELEMETRY_CADENCE_MINUTES,
        )
        self.assertEqual(
            cursor.binds["cadence_tolerance_minutes"],
            ask_system.TELEMETRY_GAP_TOLERANCE_MINUTES,
        )
        self.assertIn("2 intervals longer than 15 minutes", answer)
        self.assertIn("timestamped telemetry rows", answer)
        self.assertIn("+0200", answer)
        self.assertIn("12 telemetry rows rejected for missing values", answer)
        self.assertIn("does not by itself prove a sensor outage", answer)

    def test_risk_status_compares_latest_reading_with_statistical_thresholds(self):
        cursor = FakeCursor(
            row=(
                datetime(2026, 9, 21, 10),
                Decimal("0.0800"),
                Decimal("0.0300"),
                Decimal("0.1010"),
                Decimal("2.1513"),
                Decimal("2.9600"),
                datetime(2026, 12, 3, 17),
                "telemetry.csv",
            )
        )

        row = ask_system.query_view(cursor, "risk_status")
        answer = ask_system.format_answer("risk_status", row)

        self.assertIn("V_ACTIVE_RISK_THRESHOLDS", cursor.sql)
        self.assertEqual(cursor.binds, {"station_code": ask_system.STATION_CODE})
        self.assertIn("within the configured low-warning band", answer)
        self.assertIn("not engineering or power-generation limits", answer)
        self.assertIn("not a live reading", answer)

    def test_alert_summary_groups_status_and_resolution_time(self):
        rows = [
            (
                "LOW_WATER_LEVEL",
                "HIGH",
                "OPEN",
                2,
                datetime(2026, 9, 1, 10),
                datetime(2026, 9, 2, 10),
                None,
            ),
            (
                "HIGH_WATER_LEVEL",
                "HIGH",
                "RESOLVED",
                1,
                datetime(2026, 8, 1, 10),
                datetime(2026, 8, 1, 12),
                Decimal("120"),
            ),
            (
                "LOW_WATER_LEVEL",
                "MEDIUM",
                "ACKNOWLEDGED",
                1,
                datetime(2026, 8, 2, 10),
                datetime(2026, 8, 2, 10),
                None,
            ),
        ]
        cursor = FakeCursor(rows=rows)

        result = ask_system.query_view(cursor, "alert_summary")
        answer = ask_system.format_answer("alert_summary", result)

        self.assertIn("GROUP BY alert_type, severity, alert_status", cursor.sql)
        self.assertIn(
            "4 alert records: 1 acknowledged, 2 open, 1 resolved",
            answer,
        )
        self.assertIn("average resolution time 2.0 hours", answer)
        self.assertIn("not proof that the latest reading is still beyond", answer)

    def test_threshold_periods_group_contiguous_telemetry_and_report_duration(self):
        cursor = FakeCursor(
            rows=[
                (
                    1,
                    "LOW",
                    datetime(2026, 8, 1, 10),
                    datetime(2026, 8, 1, 12),
                    9,
                    Decimal("120"),
                )
            ]
        )

        result = ask_system.query_view(cursor, "threshold_periods")
        answer = ask_system.format_answer("threshold_periods", result)

        self.assertIn("V_WATER_LEVEL_OBSERVATIONS", cursor.sql)
        self.assertIn("V_ACTIVE_RISK_THRESHOLDS", cursor.sql)
        self.assertIn("LAG(", cursor.sql)
        self.assertIn("NUMTODSINTERVAL", cursor.sql)
        self.assertEqual(
            cursor.binds,
            {
                "station_code": ask_system.STATION_CODE,
                "gap_tolerance_minutes": 30,
                "minimum_duration_minutes": 60,
            },
        )
        self.assertIn("low period", answer)
        self.assertIn("2.0 hours across 9 recorded samples", answer)
        self.assertIn("not a live status", answer)

    def test_threshold_periods_report_missing_threshold_configuration(self):
        answer = ask_system.format_answer(
            "threshold_periods",
            [(0, None, None, None, None, None)],
        )

        self.assertIn("no active statistical threshold configuration", answer)

    def test_forecast_threshold_check_uses_saved_forecasts_and_threshold_view(self):
        rows = [
            (
                "Seasonal monthly average",
                datetime(2027, 1, 1),
                Decimal("0.1200"),
                Decimal("0.0200"),
                Decimal("0.2200"),
                95,
                datetime(2026, 9, 1),
                datetime(2026, 12, 3, 17),
                Decimal("0.0300"),
                Decimal("0.1010"),
                Decimal("2.1513"),
                Decimal("2.9600"),
            )
        ]
        cursor = FakeCursor(rows=rows)

        result = ask_system.query_view(cursor, "forecast_threshold_check")
        answer = ask_system.format_answer("forecast_threshold_check", result)

        self.assertIn("V_FORECAST_VALUES", cursor.sql)
        self.assertIn("V_ACTIVE_RISK_THRESHOLDS", cursor.sql)
        self.assertIn("ROW_NUMBER()", cursor.sql)
        self.assertIn("nominal lower bound reaches critical low", answer)
        self.assertIn("cannot determine whether water is sufficient", answer)

    def test_operations_brief_combines_read_only_data_sections(self):
        current = [
            (datetime(2026, 9, 21, 10), Decimal("0.1170")),
            (datetime(2026, 9, 21, 9, 45), Decimal("0.1130")),
        ]
        risk = (
            datetime(2026, 9, 21, 10),
            Decimal("0.1170"),
            Decimal("0.0300"),
            Decimal("0.1010"),
            Decimal("2.1513"),
            Decimal("2.9600"),
            datetime(2026, 12, 3, 17),
            "telemetry.csv",
        )
        latest_import = (
            3,
            "telemetry.csv",
            "TELEMETRY",
            "COMPLETED",
            304937,
            186535,
            118402,
            118402,
            0,
            datetime(2026, 11, 24, 17, 36),
            datetime(2026, 11, 24, 17, 37),
        )
        monitoring = (
            304937,
            datetime(2018, 2, 27, 15, 15, tzinfo=timezone(timedelta(hours=2))),
            datetime(2026, 9, 21, 12, tzinfo=timezone(timedelta(hours=2))),
            1333,
            Decimal("142545"),
            datetime(2020, 2, 6, 17, 15, tzinfo=timezone(timedelta(hours=2))),
            datetime(2020, 5, 15, 17, tzinfo=timezone(timedelta(hours=2))),
            118402,
        )
        rejection_reasons = [
            ("TELEMETRY", "Missing water-level value", 118402, 1)
        ]
        cursor = SequencedCursor(
            [current, risk, [], latest_import, rejection_reasons, monitoring, [], []]
        )

        result = ask_system.query_view(cursor, "operations_brief")
        answer = ask_system.format_answer("operations_brief", result)

        self.assertEqual(len(cursor.sql_statements), 8)
        self.assertIn("Latest readings:", answer)
        self.assertIn("Threshold context:", answer)
        self.assertIn("Alert records:", answer)
        self.assertIn("Latest import:", answer)
        self.assertIn("Rejection reasons:", answer)
        self.assertIn("Monitoring coverage:", answer)
        self.assertIn("Forecast accuracy:", answer)
        self.assertIn("Saved forecast comparison:", answer)
        self.assertIn("not an operating recommendation", answer)

    def test_explicit_period_overrides_a_conflicting_model_intent(self):
        classified = {
            "intent": "needs_year",
            "year": None,
            "start_year": None,
            "end_year": None,
            "period": "this_month",
        }

        result = ask_system.refine_intent(
            "What was the average water level this month?",
            classified,
        )

        self.assertEqual(result["intent"], "period_summary")
        self.assertEqual(result["period"], "this_month")

    def test_typical_calendar_month_question_uses_seasonal_summary(self):
        classified = {
            "intent": "highest_months",
            "year": None,
            "start_year": None,
            "end_year": None,
            "period": None,
        }

        result = ask_system.refine_intent(
            "Which calendar months have the highest average water levels?",
            classified,
        )

        self.assertEqual(result["intent"], "seasonal_patterns")

    def test_period_bounds_handle_calendar_boundaries(self):
        now = datetime(2024, 12, 31, 15, 30, tzinfo=timezone.utc)

        self.assertEqual(
            ask_system.period_bounds("this_month", now),
            (datetime(2024, 12, 1), datetime(2025, 1, 1)),
        )
        self.assertEqual(
            ask_system.period_bounds("yesterday", now),
            (datetime(2024, 12, 30), datetime(2024, 12, 31)),
        )

    def test_current_conditions_explain_latest_and_previous_readings(self):
        readings = [
            (datetime(2026, 9, 30, 12), Decimal("0.4")),
            (datetime(2026, 9, 30, 11), Decimal("0.5")),
        ]

        answer = ask_system.format_answer("current_conditions", readings)

        self.assertIn("latest stored measurement, not a live reading", answer)
        self.assertIn("lower by 0.1000 m", answer)

    def test_period_without_rows_reports_latest_available_timestamp(self):
        cursor = FakeCursor(
            row=(
                0,
                None,
                None,
                None,
                None,
                datetime(2026, 9, 30, 12),
            )
        )

        result = ask_system.query_view(cursor, "period_summary", period="today")
        answer = ask_system.format_answer(
            "period_summary",
            result,
            period="today",
        )

        self.assertIn("V_WATER_LEVEL_OBSERVATIONS", cursor.sql)
        self.assertEqual(
            cursor.binds["end_at"] - cursor.binds["start_at"],
            timedelta(days=1),
        )
        self.assertIn("latest available reading is from", answer)
        self.assertIn("September 30, 2026", answer)

    def test_year_range_reports_missing_years_without_filling_them(self):
        cursor = FakeCursor(
            rows=[
                ("HISTORICAL", 2023, 80, Decimal("0.7"), Decimal("0.1"), Decimal("1.5")),
                ("TELEMETRY", 2025, 90, Decimal("0.8"), Decimal("0.2"), Decimal("1.6")),
            ]
        )

        results = ask_system.query_view(
            cursor,
            "year_range_comparison",
            start_year=2023,
            end_year=2025,
        )
        answer = ask_system.format_answer(
            "year_range_comparison",
            results,
            start_year=2023,
            end_year=2025,
        )

        self.assertIn("V_YEARLY_WATER_LEVELS", cursor.sql)
        self.assertNotIn("source_type = 'TELEMETRY'", cursor.sql)
        self.assertIn("2 of the 3 years", answer)
        self.assertIn("HISTORICAL", answer)
        self.assertIn("missing years aren't filled in or estimated", answer)

    def test_single_historical_year_includes_the_source_type(self):
        classified = {
            "intent": "year_summary",
            "year": None,
            "start_year": None,
            "end_year": None,
            "period": None,
        }
        cursor = FakeCursor(
            rows=[
                (
                    "HISTORICAL",
                    1974,
                    120,
                    Decimal("0.73"),
                    Decimal("0.20"),
                    Decimal("1.10"),
                )
            ]
        )

        result = ask_system.refine_intent(
            "What was the water level at Lake Burera in 1974?",
            classified,
        )
        rows = ask_system.query_view(cursor, result["intent"], year=result["year"])
        answer = ask_system.format_answer(
            result["intent"],
            rows,
            year=result["year"],
        )

        self.assertEqual(result["intent"], "year_summary")
        self.assertEqual(result["year"], 1974)
        self.assertIsNone(result.get("extreme"))
        self.assertNotIn("source_type = 'TELEMETRY'", cursor.sql)
        self.assertIn("HISTORICAL", answer)
        self.assertIn("1974", answer)

    def test_year_range_summary_uses_observations_and_reports_source_coverage(self):
        cursor = FakeCursor(
            rows=[
                (
                    "HISTORICAL",
                    5,
                    500,
                    Decimal("0.72"),
                    Decimal("0.20"),
                    Decimal("1.50"),
                )
            ]
        )

        rows = ask_system.query_view(
            cursor,
            "year_range_summary",
            start_year=2004,
            end_year=2008,
        )
        answer = ask_system.format_answer(
            "year_range_summary",
            rows,
            start_year=2004,
            end_year=2008,
        )

        self.assertIn("V_WATER_LEVEL_OBSERVATIONS", cursor.sql)
        self.assertIn("HISTORICAL", answer)
        self.assertIn("0.7200 m", answer)
        self.assertIn("5 of 5 years", answer)

    def test_average_between_years_uses_combined_range_summary(self):
        classified = {
            "intent": "year_range_comparison",
            "year": None,
            "start_year": None,
            "end_year": None,
            "extreme": None,
            "period": None,
        }

        result = ask_system.refine_intent(
            "What was the average water level between 2004 and 2008?",
            classified,
        )

        self.assertEqual(result["intent"], "year_range_summary")
        self.assertEqual(result["start_year"], 2004)
        self.assertEqual(result["end_year"], 2008)

    def test_comparison_wording_takes_priority_over_average(self):
        classified = {
            "intent": "year_range_summary",
            "year": None,
            "start_year": 2004,
            "end_year": 2024,
            "extreme": None,
            "period": None,
        }

        result = ask_system.refine_intent(
            "Compare average water levels in 2004 and 2024.",
            classified,
        )

        self.assertEqual(result["intent"], "year_pair_comparison")

    def test_explicit_year_pair_query_uses_both_named_years(self):
        cursor = FakeCursor(
            rows=[
                ("HISTORICAL", 2004, 20, Decimal("0.8"), Decimal("0.3"), Decimal("1.2")),
                ("TELEMETRY", 2024, 30, Decimal("0.9"), Decimal("0.4"), Decimal("1.4")),
            ]
        )

        rows = ask_system.query_view(
            cursor,
            "year_pair_comparison",
            start_year=2004,
            end_year=2024,
        )
        answer = ask_system.format_answer(
            "year_pair_comparison",
            rows,
            start_year=2004,
            end_year=2024,
        )

        self.assertIn("calendar_year IN (:start_year, :end_year)", cursor.sql)
        self.assertEqual(cursor.binds["start_year"], 2004)
        self.assertEqual(cursor.binds["end_year"], 2024)
        self.assertIn("2004 and 2024", answer)
        self.assertNotIn("of the 21 years", answer)

    def test_all_time_extreme_is_selected_from_all_sources(self):
        classified = {
            "intent": "historical_extreme",
            "year": None,
            "start_year": None,
            "end_year": None,
            "extreme": None,
            "period": None,
        }
        cursor = FakeCursor(
            row=("HISTORICAL", datetime(2004, 5, 1, 12), Decimal("2.7"))
        )

        result = ask_system.refine_intent(
            "What was the highest water level ever recorded?",
            classified,
        )
        reading = ask_system.query_view(
            cursor,
            result["intent"],
            extreme=result["extreme"],
        )
        answer = ask_system.format_answer(
            result["intent"],
            reading,
            extreme=result["extreme"],
        )

        self.assertEqual(result["extreme"], "highest")
        self.assertNotIn("source_type = 'TELEMETRY'", cursor.sql)
        self.assertIn("highest accepted reading", answer)
        self.assertIn("HISTORICAL source", answer)

    def test_monthly_and_seasonal_history_queries_include_all_sources(self):
        cursor = FakeCursor()

        ask_system.query_view(cursor, "monthly_trend", year=1974)
        monthly_sql = cursor.sql
        ask_system.query_view(cursor, "seasonal_patterns")
        seasonal_sql = cursor.sql

        self.assertIn("SELECT source_type, month_start", monthly_sql)
        self.assertNotIn("source_type = 'TELEMETRY'", monthly_sql)
        self.assertNotIn("source_type = 'TELEMETRY'", seasonal_sql)

    def test_seasonal_summary_uses_calendar_month_names(self):
        rows = [
            (5, Decimal("1.1887"), 9),
            (3, Decimal("0.5993"), 8),
        ]

        answer = ask_system.format_answer("seasonal_patterns", rows)

        self.assertIn("May has the highest average", answer)
        self.assertIn("March has the lowest", answer)
        self.assertIn("not a rainy-season or dry-season classification", answer)

    def test_unsupported_questions_receive_a_grounded_refusal(self):
        answer = ask_system.format_answer("unsupported", None)

        self.assertIn("can't answer that from the available", answer)
        self.assertIn("electricity generation", answer)

    def test_seven_day_request_requires_a_stored_database_forecast(self):
        classified = {
            "intent": "forecast_values",
            "year": None,
            "start_year": None,
            "end_year": None,
            "period": None,
        }

        questions = (
            "What will the water level be in 7 days?",
            "What will the water level be in 14 days?",
            "What will the water level be in 2 weeks?",
        )
        for question in questions:
            with self.subTest(question=question):
                result = ask_system.refine_intent(question, classified.copy())
                answer = ask_system.format_answer(result["intent"], None)

                self.assertEqual(result["intent"], "daily_forecast_unavailable")
                self.assertIn("no stored daily forecast", answer)
                self.assertIn("already generated and saved by the database", answer)
                self.assertIn("stored monthly forecast values", answer)

    def test_unrelated_week_ahead_questions_stay_unsupported(self):
        classified = {
            "intent": "daily_forecast_unavailable",
            "year": None,
            "start_year": None,
            "end_year": None,
            "period": None,
        }

        for question in (
            "Will rainfall be high next week?",
            "Will the water level be enough to make power?",
        ):
            with self.subTest(question=question):
                result = ask_system.refine_intent(question, classified.copy())
                self.assertEqual(result["intent"], "unsupported")

    def test_next_month_question_uses_stored_forecast_values(self):
        classified = {
            "intent": "period_summary",
            "year": None,
            "start_year": None,
            "end_year": None,
            "period": "this_month",
        }

        result = ask_system.refine_intent(
            "What will the water level be next month?",
            classified,
        )

        self.assertEqual(result["intent"], "forecast_values")
        self.assertIsNone(result["period"])

    def test_forecast_value_query_uses_latest_runs_and_read_only_views(self):
        cursor = FakeCursor()

        ask_system.query_view(cursor, "forecast_values")

        self.assertIn("V_FORECAST_VALUES", cursor.sql)
        self.assertIn("V_WATER_LEVEL_OBSERVATIONS", cursor.sql)
        self.assertIn("ROW_NUMBER()", cursor.sql)
        self.assertEqual(cursor.binds, {"station_code": ask_system.STATION_CODE})

    def test_forecast_values_answer_discloses_origin_and_staleness(self):
        rows = [
            (
                "Seasonal monthly average",
                datetime(2026, 10, 1),
                Decimal("0.8"),
                Decimal("-0.2"),
                Decimal("1.8"),
                95,
                datetime(2026, 9, 1),
                datetime(2026, 12, 3),
                datetime(2026, 9, 21, 10),
            )
        ]

        answer = ask_system.format_answer("forecast_values", rows)

        self.assertIn("October 2026 predicted 0.8000 m", answer)
        self.assertIn("generated on December 03, 2026", answer)
        self.assertIn("telemetry through September 2026", answer)
        self.assertIn("targets that have already passed", answer)
        self.assertIn("not calibrated or guaranteed limits", answer)

    def test_alert_history_includes_status_and_resolution_time(self):
        rows = [
            (
                "HIGH",
                "LOW_WATER_LEVEL",
                "RESOLVED",
                "Observed level 0.0940 m crossed the configured high threshold of 0.1010 m.",
                datetime(2026, 9, 1, 10),
                datetime(2026, 9, 2, 11),
            ),
            (
                "CRITICAL",
                "HIGH_WATER_LEVEL",
                "RESOLVED",
                "Observed level 3.1000 m crossed the configured critical threshold of 2.9600 m.",
                datetime(2026, 8, 1, 10),
                datetime(2026, 8, 2, 11),
            ),
        ]
        cursor = FakeCursor(rows=rows)

        fetched = ask_system.query_view(cursor, "alert_history")
        answer = ask_system.format_answer("alert_history", fetched)

        self.assertIn("V_RISK_ALERT_HISTORY", cursor.sql)
        self.assertIn("(resolved), created", answer)
        self.assertIn("resolved September 02, 2026", answer)
        self.assertIn("configured low warning threshold of 0.1010 m", answer)
        self.assertIn("configured high critical threshold of 2.9600 m", answer)
        self.assertNotIn("configured high threshold", answer)


if __name__ == "__main__":
    unittest.main()
