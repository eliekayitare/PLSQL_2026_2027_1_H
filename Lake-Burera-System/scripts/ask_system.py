import calendar
import getpass
import json
import os
import re
import sys
from datetime import datetime, timedelta, timezone
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

import oracledb
from dotenv import load_dotenv


PROJECT_DIR = Path(__file__).resolve().parents[1]
load_dotenv(PROJECT_DIR / ".env")

DB_USER = os.getenv("ORACLE_USER")
DB_PASSWORD = os.getenv("ORACLE_PASSWORD")
DB_DSN = os.getenv("ORACLE_DSN")
APP_USERNAME = os.getenv("APP_USERNAME")
OLLAMA_URL = os.getenv("OLLAMA_URL", "http://localhost:11434")
OLLAMA_MODEL = os.getenv("OLLAMA_MODEL", "qwen2.5:3b")
OLLAMA_REQUEST_TIMEOUT_SECONDS = int(
    os.getenv("OLLAMA_REQUEST_TIMEOUT_SECONDS", "120")
)
STATION_CODE = "294702"
TELEMETRY_CADENCE_MINUTES = 15
TELEMETRY_GAP_TOLERANCE_MINUTES = 0.1
THRESHOLD_PERIOD_GAP_MINUTES = 30
MIN_PROLONGED_PERIOD_MINUTES = 60

INTENTS = {
    "current_conditions",
    "period_summary",
    "year_summary",
    "year_range_comparison",
    "year_pair_comparison",
    "year_range_summary",
    "historical_extreme",
    "overview",
    "monthly_trend",
    "highest_months",
    "seasonal_patterns",
    "import_quality",
    "rejection_reasons",
    "rejected_records",
    "latest_import",
    "monitoring_gaps",
    "risk_status",
    "threshold_periods",
    "alert_summary",
    "forecast_threshold_check",
    "operations_brief",
    "capabilities",
    "forecast_comparison",
    "forecast_values",
    "open_alerts",
    "alert_history",
    "daily_forecast_unavailable",
    "unsupported",
    "needs_year",
    "needs_year_range",
    "needs_extreme",
    "needs_period",
}


def classify_question(question):
    direct_result = {
        "intent": "unsupported",
        "year": None,
        "start_year": None,
        "end_year": None,
        "extreme": None,
        "period": None,
    }
    direct_result = refine_intent(question, direct_result)
    if direct_result["intent"] == "capabilities":
        return direct_result

    parsed_url = urllib.parse.urlparse(OLLAMA_URL)
    if parsed_url.hostname not in {"localhost", "127.0.0.1", "::1"}:
        raise ValueError("OLLAMA_URL must point to a local Ollama server.")

    schema = {
        "type": "object",
        "properties": {
            "intent": {"type": "string", "enum": sorted(INTENTS)},
            "year": {"type": ["integer", "null"]},
            "start_year": {"type": ["integer", "null"]},
            "end_year": {"type": ["integer", "null"]},
            "extreme": {
                "type": ["string", "null"],
                "enum": ["highest", "lowest", None],
            },
            "period": {
                "type": ["string", "null"],
                "enum": ["today", "yesterday", "this_month", "this_year", None],
            },
        },
        "required": [
            "intent",
            "year",
            "start_year",
            "end_year",
            "period",
            "extreme",
        ],
    }
    request_body = {
        "model": OLLAMA_MODEL,
        "stream": False,
        "format": schema,
        "options": {"temperature": 0},
        "messages": [
            {
                "role": "system",
                "content": (
                    "Classify the user's question into exactly one allowed intent. "
                    "Return only the required JSON fields. Never write SQL or answer "
                    "the question. Use current_conditions for the latest telemetry "
                    "reading, its immediately preceding reading, or their difference. "
                    "Use period_summary for today, yesterday, this month, or this year; "
                    "set period to the matching value. Never use seasonal_patterns "
                    "for 'this month'; it means the current calendar period. Use "
                    "year_summary for one calendar year, year_range_comparison "
                    "for year-by-year results across a range, and "
                    "year_pair_comparison for comparing two explicitly named "
                    "years. Use "
                    "year_range_summary for a combined average/minimum/maximum "
                    "over a range. Use historical_extreme for the highest or "
                    "lowest individual accepted reading across all years. "
                    "If an all-time extreme question does not say highest or "
                    "lowest, use needs_extreme. "
                    "Historical requests must search all data sources, not only "
                    "TELEMETRY. Use needs_year when a requested monthly "
                    "trend or yearly summary has no year, and needs_year_range when "
                    "a year comparison lacks either boundary. Use "
                    "monthly_trend for month-by-month results in a specified year, "
                    "seasonal_patterns for typical average levels across calendar "
                    "months or questions using 'generally', 'usually', or "
                    "'seasonal'. Use highest_months only for the three highest "
                    "individual month-year averages in the historical record. "
                    "For highest or lowest single readings use "
                    "historical_extreme and set extreme to highest or lowest. "
                    "Use import_quality for general import batch totals, "
                    "rejection_reasons for rejection-reason counts, "
                    "rejected_records for rejected rows in the latest import, "
                    "latest_import for the newest batch status, and "
                    "monitoring_gaps for gaps between timestamped staged "
                    "telemetry rows and imported missing-value counts. "
                    "Use risk_status for the latest telemetry level compared "
                    "with configured statistical alert bands, alert_summary "
                    "for counts by alert type, severity and status, "
                    "threshold_periods for sustained telemetry periods beyond "
                    "the configured warning bands, "
                    "forecast_threshold_check for saved monthly forecast "
                    "values compared with those statistical bands, and "
                    "operations_brief for a combined current-data summary. "
                    "Use capabilities to describe supported questions and "
                    "known data limits. "
                    "forecast_comparison only for forecast accuracy metrics, "
                    "forecast_values for stored monthly predictions and their "
                    "bounds. Use daily_forecast_unavailable for requests for "
                    "daily or weekly predictions: only report forecasts already "
                    "stored by the database; never calculate predictions from "
                    "raw readings in the Q&A. Use open_alerts for active "
                    "alerts and alert_history for recent alerts in any status. "
                    "Use overview for a general "
                    "historical summary. Use unsupported for rainfall, weather, "
                    "electricity generation, engineering operating limits, another "
                    "station, seasonal "
                    "rainfall classifications, or anything else not directly "
                    "answerable from the listed database views. Do not guess missing "
                    "years or facts. Set unused fields to null."
                ),
            },
            {"role": "user", "content": question},
        ],
    }
    request = urllib.request.Request(
        OLLAMA_URL.rstrip("/") + "/api/chat",
        data=json.dumps(request_body).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )

    try:
        with urllib.request.urlopen(
            request,
            timeout=OLLAMA_REQUEST_TIMEOUT_SECONDS,
        ) as response:
            response_body = json.loads(response.read().decode("utf-8"))
    except TimeoutError as error:
        raise RuntimeError(
            "Local Ollama did not respond within "
            f"{OLLAMA_REQUEST_TIMEOUT_SECONDS} seconds. Check that the model "
            "is loaded and the machine has enough memory."
        ) from error
    except urllib.error.URLError as error:
        raise RuntimeError(
            "Could not reach local Ollama. Start Ollama and verify OLLAMA_MODEL."
        ) from error

    try:
        result = json.loads(response_body["message"]["content"])
    except (KeyError, TypeError, json.JSONDecodeError) as error:
        raise RuntimeError("Ollama returned an invalid intent response.") from error

    result = refine_intent(question, result)

    if result.get("intent") not in INTENTS:
        raise ValueError("The question did not map to a supported data view.")

    if result.get("extreme") not in {None, "highest", "lowest"}:
        raise ValueError("The model returned an invalid historical extreme.")

    for field in ("year", "start_year", "end_year"):
        value = result.get(field)
        if value is not None and (
            isinstance(value, bool)
            or not isinstance(value, int)
            or value < 1900
            or value > 2100
        ):
            raise ValueError(f"The model returned an invalid {field.replace('_', ' ')}.")

    if result["intent"] == "monthly_trend" and result["year"] is None:
        result["intent"] = "needs_year"

    if result["intent"] == "year_summary" and result["year"] is None:
        result["intent"] = "needs_year"

    if result["intent"] in {
        "year_range_comparison",
        "year_pair_comparison",
        "year_range_summary",
    }:
        start_year = result["start_year"]
        end_year = result["end_year"]
        if start_year is None or end_year is None or start_year > end_year:
            result["intent"] = "needs_year_range"

    if result["intent"] == "historical_extreme" and result.get("extreme") is None:
        result["intent"] = "needs_extreme"

    if result["intent"] == "period_summary" and result["period"] not in {
        "today",
        "yesterday",
        "this_month",
        "this_year",
    }:
        result["intent"] = "needs_period"

    return result


def refine_intent(question, result):
    normalized_question = question.casefold()
    capabilities_cues = (
        "what can you do",
        "what can i ask",
        "what questions can i ask",
        "what are your capabilities",
        "what are your limits",
        "what are your limitations",
        "supported questions",
        "capabilities",
        "limitations",
    )
    if any(cue in normalized_question for cue in capabilities_cues):
        result["intent"] = "capabilities"
        return result

    unsupported_topic_cues = (
        "rainfall",
        "weather",
        "electricity",
        "power",
        "turbine",
        "hydropower",
        "energy generation",
        "power output",
        "operating limit",
        "engineering limit",
        "safety limit",
    )
    unsupported_location_cues = (
        "lake kivu",
        "lake ruhondo",
        "lake victoria",
        "lake muhazi",
        "other lake",
        "another lake",
        "different lake",
        "other station",
        "another station",
        "different station",
    )
    requested_station_codes = re.findall(
        r"\bstation(?:\s+code)?\s*(?:#|no\.?|number)?\s*(\d+)\b",
        normalized_question,
    )
    if (
        any(cue in normalized_question for cue in unsupported_topic_cues)
        or any(cue in normalized_question for cue in unsupported_location_cues)
        or any(code != STATION_CODE for code in requested_station_codes)
    ):
        result["intent"] = "unsupported"
        return result

    current_condition_cues = (
        "latest stored water level",
        "latest available water level",
        "current water level",
        "latest lake level",
        "latest stored reading",
        "latest available reading",
        "latest telemetry",
        "most recent water level",
        "most recent reading",
    )
    if any(cue in normalized_question for cue in current_condition_cues):
        result["intent"] = "current_conditions"
        return result

    operations_cues = (
        "planning summary",
        "planning overview",
        "operational summary",
        "operations brief",
        "overall lake status",
        "overall system status",
        "summarize everything",
        "full operational summary",
    )
    if any(cue in normalized_question for cue in operations_cues):
        result["intent"] = "operations_brief"
        return result

    asks_forecast = any(
        cue in normalized_question
        for cue in ("forecast", "predicted", "prediction")
    )
    asks_threshold = any(
        cue in normalized_question
        for cue in ("threshold", "warning band", "critical band", "alert band")
    )
    if asks_forecast and asks_threshold:
        result["intent"] = "forecast_threshold_check"
        return result

    risk_status_cues = (
        "alert threshold",
        "configured threshold",
        "water-level threshold",
        "water level threshold",
        "warning threshold",
        "critical threshold",
        "low warning",
        "low critical",
        "high warning",
        "high critical",
        "current risk status",
        "current risk level",
        "is the latest reading low",
        "is the water level low",
    )
    if any(cue in normalized_question for cue in risk_status_cues):
        result["intent"] = "risk_status"
        return result

    alert_summary_cues = (
        "alert summary",
        "alert statistics",
        "alert counts",
        "alert count",
        "how many alerts",
        "alerts by type",
        "alerts by severity",
        "open versus resolved",
        "open vs resolved",
        "how many resolved alerts",
    )
    asks_alert_count = (
        "alert" in normalized_question
        and any(
            cue in normalized_question
            for cue in ("how many", "number of", "count", "statistics", "summary")
        )
    )
    if asks_alert_count or any(
        cue in normalized_question for cue in alert_summary_cues
    ):
        result["intent"] = "alert_summary"
        return result

    rejection_cues = (
        "reject",
        "rejection",
        "invalid record",
        "validation error",
    )
    rejection_detail_cues = (
        "which records",
        "show records",
        "list records",
        "rejected rows",
        "specific records",
    )
    if any(cue in normalized_question for cue in rejection_cues):
        result["intent"] = (
            "rejected_records"
            if any(cue in normalized_question for cue in rejection_detail_cues)
            else "rejection_reasons"
        )
        return result

    latest_import_cues = (
        "latest import",
        "last import",
        "most recent import",
        "latest batch",
        "last batch",
        "batch status",
    )
    if any(cue in normalized_question for cue in latest_import_cues):
        result["intent"] = "latest_import"
        return result

    monitoring_cues = (
        "monitoring gap",
        "data gap",
        "telemetry gap",
        "missing measurement",
        "missing telemetry",
        "data coverage",
        "monitoring coverage",
        "sampling gap",
    )
    if any(cue in normalized_question for cue in monitoring_cues):
        result["intent"] = "monitoring_gaps"
        return result

    forecast_comparison_cues = (
        "how do the saved monthly forecasts compare",
        "compare the saved monthly forecasts",
        "compare saved monthly forecasts",
        "forecast accuracy",
        "which forecast method is better",
    )
    if any(cue in normalized_question for cue in forecast_comparison_cues):
        result["intent"] = "forecast_comparison"
        return result

    threshold_period_cues = (
        "prolonged low",
        "prolonged high",
        "sustained low",
        "sustained high",
        "how long has the water level stayed",
        "how long has the water level been",
        "how long has it been below",
        "how long has it been above",
        "low-water periods",
        "high-water periods",
        "periods below the low",
        "periods above the high",
        "duration of low-water",
        "duration of high-water",
    )
    if any(cue in normalized_question for cue in threshold_period_cues):
        result["intent"] = "threshold_periods"
        return result

    has_water_context = any(
        phrase in normalized_question
        for phrase in (
            "water level",
            "water-level",
            "lake level",
            "lake burera",
            "telemetry",
            "reading",
        )
    )
    years = sorted({
        int(year)
        for year in re.findall(r"\b(?:19|20)\d{2}\b", normalized_question)
    })
    if has_water_context and len(years) == 2:
        asks_comparison = any(
            cue in normalized_question
            for cue in ("compare", "comparison", "versus", " vs ")
        )
        asks_pair = any(
            cue in normalized_question
            for cue in (" and ", " with ", " versus ", " vs ")
        ) and "between" not in normalized_question
        asks_combined_summary = any(
            cue in normalized_question
            for cue in ("average", "mean", "overall", "between")
        )
        result["intent"] = (
            "year_pair_comparison"
            if asks_comparison and asks_pair
            else (
                "year_range_comparison"
                if asks_comparison or not asks_combined_summary
                else "year_range_summary"
            )
        )
        result["start_year"] = min(years)
        result["end_year"] = max(years)
        result["year"] = None
        result["extreme"] = None
        return result

    if has_water_context and len(years) == 1 and any(
        cue in normalized_question for cue in ("in ", "during ", "for ")
    ):
        result["intent"] = (
            "monthly_trend"
            if any(
                cue in normalized_question
                for cue in ("monthly", "by month", "each month")
            )
            else "year_summary"
        )
        result["year"] = years[0]
        result["start_year"] = None
        result["end_year"] = None
        result["extreme"] = None
        return result

    if has_water_context and any(
        cue in normalized_question
        for cue in ("ever", "all time", "all-time", "recorded highest", "recorded lowest")
    ):
        if any(cue in normalized_question for cue in ("highest", "maximum", "max ")):
            result["intent"] = "historical_extreme"
            result["extreme"] = "highest"
            return result
        if any(cue in normalized_question for cue in ("lowest", "minimum", "min ")):
            result["intent"] = "historical_extreme"
            result["extreme"] = "lowest"
            return result

    short_horizon_cues = (
        "in 7 days",
        "in seven days",
        "after 7 days",
        "after seven days",
        "next 7 days",
        "next seven days",
        "7-day forecast",
        "seven-day forecast",
        "7 day forecast",
        "seven day forecast",
        "one week",
        "next week",
        "in a week",
        "two weeks",
        "2 weeks",
        "fortnight",
        "over the coming week",
        "over the next week",
    )
    if has_water_context and any(
        cue in normalized_question for cue in short_horizon_cues
    ):
        result["intent"] = "daily_forecast_unavailable"
        return result
    if has_water_context and re.search(
        r"\b(?:in|after|within|next)\s+\d+\s+days?\b",
        normalized_question,
    ):
        result["intent"] = "daily_forecast_unavailable"
        return result
    if has_water_context and re.search(
        r"\b(?:in|after|within|next)\s+\d+\s+weeks?\b",
        normalized_question,
    ):
        result["intent"] = "daily_forecast_unavailable"
        return result

    monthly_forecast_cues = (
        "in a month",
        "in one month",
        "one month from now",
        "a month from now",
        "next month",
    )
    if has_water_context and any(
        cue in normalized_question for cue in monthly_forecast_cues
    ):
        result["intent"] = "forecast_values"
        result["period"] = None
        return result

    if result.get("intent") == "unsupported":
        return result

    if has_water_context and result.get("period") in {
        "today",
        "yesterday",
        "this_month",
        "this_year",
    }:
        result["intent"] = "period_summary"
        result["year"] = None
        result["start_year"] = None
        result["end_year"] = None
        return result

    seasonal_cues = (
        "seasonal",
        "seasonality",
        "calendar month",
        "month of the year",
        "months generally",
        "months usually",
        "by month across",
        "by calendar month",
    )
    asks_typical_month = (
        "which months" in normalized_question
        and any(word in normalized_question for word in ("average", "highest", "lowest"))
    )
    if has_water_context and (
        any(cue in normalized_question for cue in seasonal_cues)
        or asks_typical_month
    ):
        result["intent"] = "seasonal_patterns"
        result["period"] = None
        result["year"] = None
        result["start_year"] = None
        result["end_year"] = None

    return result


def period_bounds(period, now=None):
    now = now or datetime.now(timezone.utc)
    today = now.replace(hour=0, minute=0, second=0, microsecond=0)

    if period == "today":
        start_at = today
        end_at = today + timedelta(days=1)
    elif period == "yesterday":
        end_at = today
        start_at = today - timedelta(days=1)
    elif period == "this_month":
        start_at = today.replace(day=1)
        if start_at.month == 12:
            end_at = start_at.replace(year=start_at.year + 1, month=1)
        else:
            end_at = start_at.replace(month=start_at.month + 1)
    elif period == "this_year":
        start_at = today.replace(month=1, day=1)
        end_at = start_at.replace(year=start_at.year + 1)
    else:
        raise ValueError("Unsupported reporting period.")

    return start_at.replace(tzinfo=None), end_at.replace(tzinfo=None)


def query_view(
    cursor,
    intent,
    year=None,
    start_year=None,
    end_year=None,
    extreme=None,
    period=None,
):
    if intent == "current_conditions":
        cursor.execute("""
            SELECT observed_at, water_level_m
            FROM V_WATER_LEVEL_OBSERVATIONS
            WHERE station_code = :station_code
              AND source_type = 'TELEMETRY'
            ORDER BY observed_at DESC
            FETCH FIRST 2 ROWS ONLY
        """, station_code=STATION_CODE)
        return cursor.fetchall()

    if intent == "period_summary":
        start_at, end_at = period_bounds(period)
        cursor.execute("""
            SELECT COUNT(*), ROUND(AVG(water_level_m), 4),
                   MIN(water_level_m), MAX(water_level_m),
                   MAX(observed_at),
                   (SELECT MAX(o.observed_at)
                    FROM V_WATER_LEVEL_OBSERVATIONS o
                    WHERE o.station_code = :station_code
                      AND o.source_type = 'TELEMETRY')
            FROM V_WATER_LEVEL_OBSERVATIONS
            WHERE station_code = :station_code
              AND source_type = 'TELEMETRY'
              AND observed_at >= :start_at
              AND observed_at < :end_at
        """, station_code=STATION_CODE, start_at=start_at, end_at=end_at)
        row = cursor.fetchone()
        return {
            "count": row[0],
            "average": row[1],
            "minimum": row[2],
            "maximum": row[3],
            "latest_in_period": row[4],
            "latest_available": row[5],
        }

    if intent == "year_summary":
        cursor.execute("""
            SELECT source_type, calendar_year, reading_count,
                   average_level_m, minimum_level_m, maximum_level_m
            FROM V_YEARLY_WATER_LEVELS
            WHERE station_code = :station_code
              AND calendar_year = :year
            ORDER BY source_type
        """, station_code=STATION_CODE, year=year)
        return cursor.fetchall()

    if intent == "year_range_comparison":
        cursor.execute("""
            SELECT source_type, calendar_year, reading_count,
                   average_level_m, minimum_level_m, maximum_level_m
            FROM V_YEARLY_WATER_LEVELS
            WHERE station_code = :station_code
              AND calendar_year BETWEEN :start_year AND :end_year
            ORDER BY calendar_year, source_type
        """, station_code=STATION_CODE,
             start_year=start_year, end_year=end_year)
        return cursor.fetchall()

    if intent == "year_pair_comparison":
        cursor.execute("""
            SELECT source_type, calendar_year, reading_count,
                   average_level_m, minimum_level_m, maximum_level_m
            FROM V_YEARLY_WATER_LEVELS
            WHERE station_code = :station_code
              AND calendar_year IN (:start_year, :end_year)
            ORDER BY calendar_year, source_type
        """, station_code=STATION_CODE,
             start_year=start_year, end_year=end_year)
        return cursor.fetchall()

    if intent == "year_range_summary":
        cursor.execute("""
            SELECT source_type,
                   COUNT(DISTINCT EXTRACT(YEAR FROM observed_at))
                       AS years_with_data,
                   COUNT(*) AS reading_count,
                   ROUND(AVG(water_level_m), 4) AS average_level_m,
                   MIN(water_level_m) AS minimum_level_m,
                   MAX(water_level_m) AS maximum_level_m
            FROM V_WATER_LEVEL_OBSERVATIONS
            WHERE station_code = :station_code
              AND EXTRACT(YEAR FROM observed_at)
                  BETWEEN :start_year AND :end_year
            GROUP BY source_type
            ORDER BY source_type
        """, station_code=STATION_CODE,
             start_year=start_year, end_year=end_year)
        return cursor.fetchall()

    if intent == "historical_extreme":
        if extreme == "highest":
            cursor.execute("""
                SELECT source_type, observed_at, water_level_m
                FROM V_WATER_LEVEL_OBSERVATIONS
                WHERE station_code = :station_code
                ORDER BY water_level_m DESC, observed_at
                FETCH FIRST 1 ROWS ONLY
            """, station_code=STATION_CODE)
        elif extreme == "lowest":
            cursor.execute("""
                SELECT source_type, observed_at, water_level_m
                FROM V_WATER_LEVEL_OBSERVATIONS
                WHERE station_code = :station_code
                ORDER BY water_level_m, observed_at
                FETCH FIRST 1 ROWS ONLY
            """, station_code=STATION_CODE)
        else:
            raise ValueError("A highest or lowest historical extreme is required.")
        return cursor.fetchone()

    if intent == "seasonal_patterns":
        cursor.execute("""
            SELECT EXTRACT(MONTH FROM month_start) AS calendar_month,
                   ROUND(AVG(average_level_m), 4) AS average_level_m,
                   COUNT(*) AS months_observed
            FROM V_MONTHLY_WATER_LEVELS
            WHERE station_code = :station_code
            GROUP BY EXTRACT(MONTH FROM month_start)
            ORDER BY calendar_month
        """, station_code=STATION_CODE)
        return cursor.fetchall()

    if intent == "overview":
        cursor.execute("""
            SELECT SUM(reading_count), COUNT(*), MIN(month_start),
                   MAX(month_start), ROUND(AVG(average_level_m), 4),
                   MIN(minimum_level_m), MAX(maximum_level_m)
            FROM V_MONTHLY_WATER_LEVELS
            WHERE station_code = :station_code
        """, station_code=STATION_CODE)
        row = cursor.fetchone()
        return {
            "readings": row[0],
            "months": row[1],
            "first_month": row[2],
            "latest_month": row[3],
            "mean_monthly_level": row[4],
            "minimum_level": row[5],
            "maximum_level": row[6],
        }

    if intent == "monthly_trend":
        cursor.execute("""
            SELECT source_type, month_start, reading_count, average_level_m,
                   minimum_level_m, maximum_level_m
            FROM V_MONTHLY_WATER_LEVELS
            WHERE station_code = :station_code
              AND EXTRACT(YEAR FROM month_start) = :year
            ORDER BY month_start, source_type
        """, station_code=STATION_CODE, year=year)
        return cursor.fetchall()

    if intent == "highest_months":
        cursor.execute("""
            SELECT source_type, month_start, reading_count, average_level_m
            FROM V_MONTHLY_WATER_LEVELS
            WHERE station_code = :station_code
            ORDER BY average_level_m DESC
            FETCH FIRST 3 ROWS ONLY
        """, station_code=STATION_CODE)
        return cursor.fetchall()

    if intent == "import_quality":
        cursor.execute("""
            SELECT batch_id, file_name, source_type, batch_status,
                   staged_records, pending_records, accepted_records,
                   rejected_records, missing_value_records, rejected_percent
            FROM V_IMPORT_QUALITY
            ORDER BY batch_id
        """)
        return cursor.fetchall()

    if intent == "rejection_reasons":
        cursor.execute("""
            SELECT source_type, rejection_reason,
                   COUNT(*) AS rejected_records,
                   COUNT(DISTINCT batch_id) AS affected_batches
            FROM V_REJECTED_RECORD_DETAILS
            GROUP BY source_type, rejection_reason
            ORDER BY rejected_records DESC, source_type, rejection_reason
            FETCH FIRST 10 ROWS ONLY
        """)
        return cursor.fetchall()

    if intent == "rejected_records":
        cursor.execute("""
            WITH latest_batch AS (
                SELECT batch_id, file_name, source_type,
                       ROW_NUMBER() OVER (
                           ORDER BY NVL(completed_at, started_at) DESC, batch_id DESC
                       ) AS batch_rank
                FROM V_IMPORT_QUALITY
            ),
            latest_rejections AS (
                SELECT b.batch_id, b.file_name, b.source_type,
                       d.source_row_number, d.rejection_reason,
                       ROW_NUMBER() OVER (
                           ORDER BY d.source_row_number
                       ) AS record_rank
                FROM latest_batch b
                LEFT JOIN V_REJECTED_RECORD_DETAILS d
                    ON d.batch_id = b.batch_id
                WHERE b.batch_rank = 1
            )
            SELECT batch_id, file_name, source_type,
                   source_row_number, rejection_reason
            FROM latest_rejections
            WHERE record_rank <= 20
            ORDER BY source_row_number
        """)
        return cursor.fetchall()

    if intent == "latest_import":
        cursor.execute("""
            SELECT batch_id, file_name, source_type, batch_status,
                   staged_records, accepted_records, rejected_records,
                   missing_value_records, pending_records,
                   started_at, completed_at
            FROM V_IMPORT_QUALITY
            ORDER BY NVL(completed_at, started_at) DESC, batch_id DESC
            FETCH FIRST 1 ROWS ONLY
        """)
        return cursor.fetchone()

    if intent == "monitoring_gaps":
        cursor.execute("""
            WITH ordered_readings AS (
                SELECT batch_id, observed_at,
                       LAG(observed_at) OVER (
                           PARTITION BY batch_id ORDER BY observed_at
                       ) AS previous_at
                FROM V_TELEMETRY_STAGED_TIMESTAMPS
                WHERE observed_at IS NOT NULL
                  AND station_code = :station_code
            ),
            intervals AS (
                SELECT previous_at, observed_at,
                       (CAST(SYS_EXTRACT_UTC(observed_at) AS DATE) -
                        CAST(SYS_EXTRACT_UTC(previous_at) AS DATE)) * 1440
                           AS gap_minutes
                FROM ordered_readings
            ),
            threshold AS (
                SELECT :cadence_minutes + :cadence_tolerance_minutes
                           AS minimum_gap_minutes
                FROM dual
            ),
            telemetry_summary AS (
                SELECT COUNT(*) AS timestamped_rows,
                       MIN(i.observed_at) AS first_observation,
                       MAX(i.observed_at) AS last_observation,
                       SUM(CASE WHEN i.gap_minutes > t.minimum_gap_minutes
                                THEN 1 ELSE 0 END) AS gap_count,
                       MAX(CASE WHEN i.gap_minutes > t.minimum_gap_minutes
                                THEN i.gap_minutes END) AS longest_gap_minutes,
                       MAX(i.previous_at) KEEP (
                           DENSE_RANK FIRST ORDER BY
                           CASE WHEN i.gap_minutes > t.minimum_gap_minutes
                                THEN i.gap_minutes END DESC NULLS LAST,
                           i.observed_at DESC
                       ) AS longest_gap_start,
                       MAX(i.observed_at) KEEP (
                           DENSE_RANK FIRST ORDER BY
                           CASE WHEN i.gap_minutes > t.minimum_gap_minutes
                                THEN i.gap_minutes END DESC NULLS LAST,
                           i.observed_at DESC
                       ) AS longest_gap_end
                FROM intervals i
                CROSS JOIN threshold t
            ),
            missing_values AS (
                SELECT NVL(SUM(missing_value_records), 0)
                           AS missing_value_records
                FROM V_IMPORT_QUALITY
                WHERE source_type = 'TELEMETRY'
            )
            SELECT t.timestamped_rows, t.first_observation,
                   t.last_observation, t.gap_count, t.longest_gap_minutes,
                   t.longest_gap_start, t.longest_gap_end,
                   m.missing_value_records
            FROM telemetry_summary t
            CROSS JOIN missing_values m
        """, station_code=STATION_CODE,
             cadence_minutes=TELEMETRY_CADENCE_MINUTES,
             cadence_tolerance_minutes=TELEMETRY_GAP_TOLERANCE_MINUTES)
        row = cursor.fetchone()
        return {
            "timestamped_rows": row[0],
            "first_observation": row[1],
            "last_observation": row[2],
            "gap_count": row[3],
            "longest_gap_minutes": row[4],
            "longest_gap_start": row[5],
            "longest_gap_end": row[6],
            "missing_value_records": row[7],
        }

    if intent == "risk_status":
        cursor.execute("""
            WITH latest_reading AS (
                SELECT station_code, observed_at, water_level_m,
                       ROW_NUMBER() OVER (ORDER BY observed_at DESC) AS reading_rank
                FROM V_WATER_LEVEL_OBSERVATIONS
                WHERE station_code = :station_code
                  AND source_type = 'TELEMETRY'
            )
            SELECT l.observed_at, l.water_level_m,
                   t.low_critical_m, t.low_warning_m,
                   t.high_warning_m, t.high_critical_m,
                   t.configured_at, t.source_file
            FROM latest_reading l
            LEFT JOIN V_ACTIVE_RISK_THRESHOLDS t
                ON t.station_code = l.station_code
            WHERE l.reading_rank = 1
        """, station_code=STATION_CODE)
        return cursor.fetchone()

    if intent == "threshold_periods":
        cursor.execute("""
            WITH thresholds AS (
                SELECT station_code, low_warning_m, high_warning_m
                FROM V_ACTIVE_RISK_THRESHOLDS
                WHERE station_code = :station_code
            ),
            threshold_metadata AS (
                SELECT COUNT(*) AS threshold_count
                FROM thresholds
            ),
            classified_readings AS (
                SELECT o.observed_at,
                       CASE
                           WHEN o.water_level_m <= t.low_warning_m THEN 'LOW'
                           WHEN o.water_level_m >= t.high_warning_m THEN 'HIGH'
                       END AS period_type
                FROM V_WATER_LEVEL_OBSERVATIONS o
                JOIN thresholds t ON t.station_code = o.station_code
                WHERE o.station_code = :station_code
                  AND o.source_type = 'TELEMETRY'
            ),
            lagged_readings AS (
                SELECT observed_at,
                       period_type,
                       LAG(NVL(period_type, 'NORMAL')) OVER (
                           ORDER BY observed_at
                       ) AS previous_period_type,
                       LAG(observed_at) OVER (
                           ORDER BY observed_at
                       ) AS previous_observed_at
                FROM classified_readings
            ),
            grouped_readings AS (
                SELECT observed_at,
                       period_type,
                       SUM(
                           CASE
                               WHEN previous_observed_at IS NULL
                                 OR previous_period_type
                                    <> NVL(period_type, 'NORMAL')
                                 OR observed_at > previous_observed_at
                                    + NUMTODSINTERVAL(
                                        :gap_tolerance_minutes,
                                        'MINUTE'
                                    )
                               THEN 1
                               ELSE 0
                           END
                       ) OVER (
                           ORDER BY observed_at
                           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
                       ) AS period_group
                FROM lagged_readings
            ),
            periods AS (
                SELECT period_type,
                       MIN(observed_at) AS period_start,
                       MAX(observed_at) AS period_end,
                       COUNT(*) AS sample_count,
                       ROUND(
                           (
                               CAST(MAX(observed_at) AS DATE)
                               - CAST(MIN(observed_at) AS DATE)
                           ) * 1440,
                           1
                       ) AS duration_minutes
                FROM grouped_readings
                WHERE period_type IS NOT NULL
                GROUP BY period_type, period_group
            )
            SELECT m.threshold_count,
                   p.period_type,
                   p.period_start,
                   p.period_end,
                   p.sample_count,
                   p.duration_minutes
            FROM threshold_metadata m
            LEFT JOIN periods p
                ON p.duration_minutes >= :minimum_duration_minutes
            ORDER BY p.duration_minutes DESC, p.period_start DESC
            FETCH FIRST 10 ROWS ONLY
        """, station_code=STATION_CODE,
             gap_tolerance_minutes=THRESHOLD_PERIOD_GAP_MINUTES,
             minimum_duration_minutes=MIN_PROLONGED_PERIOD_MINUTES)
        return cursor.fetchall()

    if intent == "alert_summary":
        cursor.execute("""
            SELECT alert_type, severity, alert_status,
                   COUNT(*) AS alert_count,
                   MIN(created_at) AS first_created,
                   MAX(created_at) AS last_created,
                   AVG(CASE WHEN resolved_at IS NOT NULL
                       THEN (CAST(resolved_at AS DATE) -
                             CAST(created_at AS DATE)) * 1440
                       END) AS avg_resolution_minutes
            FROM V_RISK_ALERT_HISTORY
            WHERE station_code = :station_code
            GROUP BY alert_type, severity, alert_status
            ORDER BY alert_type, severity, alert_status
        """, station_code=STATION_CODE)
        return cursor.fetchall()

    if intent == "forecast_threshold_check":
        cursor.execute("""
            WITH latest_runs AS (
                SELECT run_id, method_code, method_name, training_end,
                       run_created_at,
                       ROW_NUMBER() OVER (
                           PARTITION BY method_code
                           ORDER BY run_created_at DESC, run_id DESC
                       ) AS run_rank
                FROM V_FORECAST_VALUES
                WHERE station_code = :station_code
            )
            SELECT r.method_name, f.target_at, f.predicted_level_m,
                   f.lower_bound_m, f.upper_bound_m, f.confidence_level,
                   r.training_end, r.run_created_at,
                   t.low_critical_m, t.low_warning_m,
                   t.high_warning_m, t.high_critical_m
            FROM latest_runs r
            JOIN V_FORECAST_VALUES f ON f.run_id = r.run_id
            LEFT JOIN V_ACTIVE_RISK_THRESHOLDS t
                ON t.station_code = :station_code
            WHERE r.run_rank = 1
            ORDER BY r.method_name, f.target_at
        """, station_code=STATION_CODE)
        return cursor.fetchall()

    if intent == "operations_brief":
        return {
            "current": query_view(cursor, "current_conditions"),
            "risk": query_view(cursor, "risk_status"),
            "alerts": query_view(cursor, "alert_summary"),
            "latest_import": query_view(cursor, "latest_import"),
            "rejection_reasons": query_view(cursor, "rejection_reasons"),
            "monitoring": query_view(cursor, "monitoring_gaps"),
            "forecast_accuracy": query_view(cursor, "forecast_comparison"),
            "forecasts": query_view(cursor, "forecast_threshold_check"),
        }

    if intent == "forecast_comparison":
        cursor.execute("""
            SELECT method_name, training_records, mae, rmse, mape, created_at
            FROM (
                SELECT method_name, training_records, mae, rmse, mape, created_at,
                       ROW_NUMBER() OVER (
                           PARTITION BY method_code ORDER BY created_at DESC
                       ) AS run_rank
                FROM V_FORECAST_COMPARISON
                WHERE station_code = :station_code
            )
            WHERE run_rank = 1
            ORDER BY method_name
        """, station_code=STATION_CODE)
        return cursor.fetchall()

    if intent == "forecast_values":
        cursor.execute("""
            WITH latest_runs AS (
                SELECT run_id, method_code, method_name, training_start,
                       training_end, forecast_origin, run_created_at,
                       ROW_NUMBER() OVER (
                           PARTITION BY method_code
                           ORDER BY run_created_at DESC, run_id DESC
                       ) AS run_rank
                FROM V_FORECAST_VALUES
                WHERE station_code = :station_code
            ),
            latest_observation AS (
                SELECT MAX(observed_at) AS latest_observed_at
                FROM V_WATER_LEVEL_OBSERVATIONS
                WHERE station_code = :station_code
                  AND source_type = 'TELEMETRY'
            )
            SELECT r.method_name, f.target_at, f.predicted_level_m,
                   f.lower_bound_m, f.upper_bound_m, f.confidence_level,
                   r.training_end, r.run_created_at,
                   o.latest_observed_at
            FROM latest_runs r
            JOIN V_FORECAST_VALUES f ON f.run_id = r.run_id
            CROSS JOIN latest_observation o
            WHERE r.run_rank = 1
            ORDER BY r.method_name, f.target_at
        """, station_code=STATION_CODE)
        return cursor.fetchall()

    if intent == "open_alerts":
        cursor.execute("""
            SELECT severity, alert_type, alert_message, created_at
            FROM V_OPEN_RISK_ALERTS
            WHERE station_code = :station_code
            ORDER BY created_at DESC
            FETCH FIRST 20 ROWS ONLY
        """, station_code=STATION_CODE)
        return cursor.fetchall()

    if intent == "alert_history":
        cursor.execute("""
            SELECT severity, alert_type, alert_status, alert_message,
                   created_at, resolved_at
            FROM V_RISK_ALERT_HISTORY
            WHERE station_code = :station_code
            ORDER BY created_at DESC
            FETCH FIRST 20 ROWS ONLY
        """, station_code=STATION_CODE)
        return cursor.fetchall()

    raise ValueError("Unsupported question intent.")


def format_answer(
    intent,
    data,
    year=None,
    start_year=None,
    end_year=None,
    extreme=None,
    period=None,
):
    def measurement(value):
        return "not available" if value is None else f"{value:.4f} m"

    def count(value):
        return "not available" if value is None else f"{value:,}"

    def percentage(value):
        return "not available" if value is None else f"{value:.2f}%"

    def alert_detail(alert_type, severity, message):
        if alert_type not in {"LOW_WATER_LEVEL", "HIGH_WATER_LEVEL"}:
            return message
        direction = "low" if alert_type == "LOW_WATER_LEVEL" else "high"
        band = "critical" if severity == "CRITICAL" else "warning"
        expected_threshold = f"configured {direction} {band} threshold"
        return re.sub(
            r"configured (?:low |high )?(?:critical|warning|low|high) threshold",
            expected_threshold,
            message,
            flags=re.IGNORECASE,
        )

    if intent == "unsupported":
        return (
            "I can't answer that from the available Lake Burera database views. "
            "I can summarize current and historical readings, import quality, "
            "alert history and configured statistical thresholds, and stored "
            "monthly forecasts. I don't have rainfall, electricity generation, "
            "engineering operating limits, other-station data, or a "
            "power-generation feasibility threshold."
        )

    if intent == "capabilities":
        return (
            "I can report the latest stored Lake Burera telemetry; summarize "
            "historical years, date ranges and calendar-month patterns; explain "
            "imports, rejected rows and monitoring gaps; summarize alert "
            "thresholds, alert history and recorded sustained low/high periods "
            "(at least one hour, with telemetry gaps no longer than 30 minutes); "
            "show saved monthly forecasts and compare "
            "them with the configured alert bands; or combine those results in "
            "an operational brief. I only have stored data, not a live sensor "
            "feed. There are no daily forecasts, rainfall records, power-output "
            "data, or engineering operating limits, so I cannot determine "
            "power-generation feasibility. Configured alert bands are "
            "statistical indicators, not safety limits."
        )

    if intent == "daily_forecast_unavailable":
        return (
            "There is no stored daily forecast for this station. I only report "
            "predictions already generated and saved by the database; I won't "
            "create a daily prediction from readings in the Q&A. The database "
            "does have stored monthly forecast values, which I can show with "
            "their forecast dates and training-data date."
        )

    if intent == "needs_year":
        return "Which calendar year should I use for that historical summary?"

    if intent == "needs_year_range":
        return "Please give me both the start year and end year to compare."

    if intent == "needs_period":
        return "Which period do you mean: today, yesterday, this month, or this year?"

    if intent == "current_conditions":
        if not data:
            return (
                "I couldn't find telemetry readings for this station. "
                "The database doesn't contain a live sensor feed."
            )

        latest_at, latest_level = data[0]
        answer = (
            f"The latest available telemetry reading for station {STATION_CODE} "
            f"was {measurement(latest_level)} on "
            f"{latest_at:%B %d, %Y at %H:%M} UTC. This is the latest stored "
            "measurement, not a live reading."
        )
        if len(data) > 1:
            previous_at, previous_level = data[1]
            difference = latest_level - previous_level
            if difference > 0:
                comparison = f"higher by {measurement(difference)}"
            elif difference < 0:
                comparison = f"lower by {measurement(abs(difference))}"
            else:
                comparison = "unchanged"
            answer += (
                f" Compared with the previous reading on "
                f"{previous_at:%B %d, %Y at %H:%M} UTC, it was {comparison}."
            )
        return answer

    if intent == "period_summary":
        period_names = {
            "today": "today",
            "yesterday": "yesterday",
            "this_month": "this month",
            "this_year": "this year",
        }
        period_name = period_names[period]
        if data["count"] == 0:
            if data["latest_available"] is None:
                return (
                    f"There are no telemetry readings for {period_name}, "
                    "and no available telemetry readings to report."
                )
            return (
                f"There are no telemetry readings for {period_name}. "
                f"The latest available reading is from "
                f"{data['latest_available']:%B %d, %Y at %H:%M} UTC, so the "
                "database doesn't provide a current reading for that period."
            )
        return (
            f"For {period_name}, I found {count(data['count'])} telemetry readings. "
            f"The average was {measurement(data['average'])}, with a range from "
            f"{measurement(data['minimum'])} to {measurement(data['maximum'])}. "
            f"The latest reading in that period was recorded on "
            f"{data['latest_in_period']:%B %d, %Y at %H:%M} UTC."
        )

    if intent == "year_summary":
        if not data:
            return (
                f"I couldn't find accepted readings for {year}. "
                "I won't estimate results for years that aren't in the database."
            )
        return (
            f"For {year}, here are the available source summaries:\n"
            + "\n".join(
                f"- {source}: {count(reading_count)} readings; average "
                f"{measurement(average)}, low {measurement(minimum)}, "
                f"high {measurement(maximum)}"
                for (
                    source, _calendar_year, reading_count,
                    average, minimum, maximum
                ) in data
            )
        )

    if intent in {"year_range_comparison", "year_pair_comparison"}:
        if not data:
            return f"I couldn't find accepted readings between {start_year} and {end_year}."
        lines = [
            f"- {int(calendar_year)} ({source}): average {measurement(average)}, "
            f"range {measurement(minimum)} to {measurement(maximum)} "
            f"({count(reading_count)} readings)"
            for source, calendar_year, reading_count, average, minimum, maximum in data
        ]
        expected_years = (
            2 if intent == "year_pair_comparison"
            else end_year - start_year + 1
        )
        available_years = {int(row[1]) for row in data}
        if intent == "year_pair_comparison":
            answer = (
                f"Here are the available summaries for {start_year} and "
                f"{end_year}:\n" + "\n".join(lines)
            )
        else:
            answer = (
                f"Here are the yearly summaries from {start_year} "
                f"through {end_year}:\n" + "\n".join(lines)
            )
        if len(available_years) < expected_years:
            answer += (
                f"\nThe database has readings for {len(available_years)} of the "
                f"{expected_years} years in that range; missing years aren't "
                "filled in or estimated."
            )
        return answer

    if intent == "year_range_summary":
        if not data:
            return (
                f"I couldn't find accepted readings between {start_year} "
                f"and {end_year}."
            )
        expected_years = end_year - start_year + 1
        lines = [
            f"- {source}: average {measurement(average)}, range "
            f"{measurement(minimum)} to {measurement(maximum)} across "
            f"{count(reading_count)} readings; data exists in "
            f"{count(years_with_data)} of {expected_years} years"
            for (
                source, years_with_data, reading_count,
                average, minimum, maximum
            ) in data
        ]
        answer = (
            f"Combined accepted-reading summaries for {start_year} to {end_year}:\n"
            + "\n".join(lines)
        )
        if any(row[1] < expected_years for row in data):
            answer += "\nMissing years are not filled in or estimated."
        return answer

    if intent == "needs_extreme":
        return "Do you want the highest or the lowest recorded water level?"

    if intent == "historical_extreme":
        if data is None:
            return "I couldn't find any accepted readings to check."
        source, observed_at, level = data
        label = "highest" if extreme == "highest" else "lowest"
        return (
            f"The {label} accepted reading in the available records was "
            f"{measurement(level)} on {observed_at:%B %d, %Y at %H:%M} UTC "
            f"({source} source)."
        )

    if intent == "seasonal_patterns":
        if not data:
            return "I couldn't find enough monthly data to summarize calendar-month patterns."
        highest = max(data, key=lambda row: row[1])
        lowest = min(data, key=lambda row: row[1])
        lines = [
            f"- {calendar.month_name[int(month)]}: "
            f"{measurement(average)} across {count(months_observed)} observed months"
            for month, average, months_observed in data
        ]
        return (
            "Here are the average monthly levels by calendar month, based on the "
            "available accepted records:\n"
            + "\n".join(lines)
            + f"\n{calendar.month_name[int(highest[0])]} has the highest average "
            f"({measurement(highest[1])}); "
            f"{calendar.month_name[int(lowest[0])]} has the lowest "
            f"({measurement(lowest[1])}). This uses calendar months, not a "
            "rainy-season or dry-season classification."
        )

    if intent == "overview":
        if data["readings"] is None:
            return (
                "I couldn't find any accepted water-level readings for this station "
                "in the reporting data."
            )
        return (
            f"Here's an overview of Lake Burera readings for station {STATION_CODE}: "
            f"{count(data['readings'])} accepted readings across "
            f"{count(data['months'])} station-months, from "
            f"{data['first_month']:%B %Y} to {data['latest_month']:%B %Y}. "
            f"The mean monthly average was {measurement(data['mean_monthly_level'])}. "
            f"Observed readings ranged from {measurement(data['minimum_level'])} "
            f"to {measurement(data['maximum_level'])}."
        )

    if intent == "monthly_trend":
        if not data:
            return (
                f"I couldn't find monthly results for {year}. "
                "Try a year within the available data period."
            )
        lines = [
            f"- {month:%B} ({source}): average {measurement(average)}, "
            f"range {measurement(minimum)} to {measurement(maximum)} "
            f"({count(reading_count)} readings)"
            for source, month, reading_count, average, minimum, maximum in data
        ]
        return f"Here are the monthly results for {year}:\n" + "\n".join(lines)

    if intent == "highest_months":
        if not data:
            return "I couldn't find monthly averages to compare."
        return "The three highest monthly averages in the available records are:\n" + "\n".join(
            f"- {month:%B %Y} ({source}): {measurement(average)} "
            f"({count(reading_count)} readings)"
            for source, month, reading_count, average in data
        )

    if intent == "import_quality":
        if not data:
            return "I couldn't find any import batches in the reporting data."
        return "Here's the import summary:\n" + "\n".join(
            f"- Batch {batch_id}, {filename} ({source}): {status.lower()}; "
            f"{count(staged)} staged, {count(accepted)} accepted, "
            f"{count(rejected)} rejected, {count(missing)} missing, "
            f"{count(pending)} pending "
            f"(rejected: {rejected_percent:.2f}%)"
            if rejected_percent is not None
            else (
                f"- Batch {batch_id}, {filename} ({source}): {status.lower()}; "
                f"{count(staged)} staged, {count(accepted)} accepted, "
                f"{count(rejected)} rejected, {count(missing)} missing, "
                f"{count(pending)} pending; no completed report yet."
            )
            for (
                batch_id, filename, source, status, staged, pending,
                accepted, rejected, missing, rejected_percent
            ) in data
        )

    if intent == "rejection_reasons":
        if not data:
            return "There are no rejected records in the import reporting data."
        return (
            "Here are the most common recorded rejection reasons:\n"
            + "\n".join(
            f"- {source}: {count(rejected)} records across "
            f"{count(batches)} batch(es) — {reason}"
            for source, reason, rejected, batches in data
            )
        )

    if intent == "rejected_records":
        if not data:
            return "There is no import batch available to check for rejected records."
        batch_id, filename, source, source_row, _reason = data[0]
        if source_row is None:
            return (
            f"The latest import is batch {batch_id}, {filename} ({source}); "
            "it has no rejected records."
            )
        return (
            f"Rejected records from the latest import, batch {batch_id}, "
            f"{filename} ({source}; up to 20 shown):\n"
            + "\n".join(
            f"- Source row {row_number}: {reason}"
            for (
                _batch_id, _filename, _source, row_number, reason
            ) in data
            )
        )

    if intent == "latest_import":
        if data is None:
            return "There are no import batches in the reporting data."
        (
            batch_id, filename, source, status, staged, accepted, rejected,
            missing, pending, started_at, completed_at
        ) = data
        completion = (
            f", completed {completed_at:%B %d, %Y at %H:%M} UTC"
            if completed_at is not None
            else ", not yet completed"
        )
        return (
            f"The latest import is batch {batch_id}, {filename} ({source}). "
            f"It is {status.lower()}, started "
            f"{started_at:%B %d, %Y at %H:%M} UTC{completion}; "
            f"{count(staged)} staged, {count(accepted)} accepted, "
            f"{count(rejected)} rejected, including "
            f"{count(missing)} missing-value records, and "
            f"{count(pending)} pending."
        )

    if intent == "monitoring_gaps":
        if data["timestamped_rows"] == 0:
            return (
            "There are no valid staged telemetry timestamps to assess for "
            "monitoring gaps."
            )
        longest_gap = (
            f"The longest interval was "
            f"{data['longest_gap_minutes']:,.1f} minutes, between "
            f"{data['longest_gap_start']:%B %d, %Y at %H:%M %z} and "
            f"{data['longest_gap_end']:%B %d, %Y at %H:%M %z}. "
            if data["longest_gap_minutes"] is not None
            else "No interval exceeded the 15-minute reference. "
        )
        return (
            f"I found {count(data['gap_count'])} intervals longer than "
            f"{TELEMETRY_CADENCE_MINUTES} minutes between timestamped telemetry "
            f"rows, across {count(data['timestamped_rows'])} timestamped rows "
            f"from {data['first_observation']:%B %d, %Y} to "
            f"{data['last_observation']:%B %d, %Y}. "
            + longest_gap
            + f"Separately, import reports record "
            f"{count(data['missing_value_records'])} telemetry rows rejected "
            "for missing values. A long interval between accepted readings "
            "does not by itself prove a sensor outage or count additional "
            "missing rows; timestamps can be irregular and rejected rows are "
            "reported separately."
        )

    if intent == "threshold_periods":
        if not data:
            return (
                "There are no stored telemetry periods to compare with the "
                "configured warning bands."
            )
        if data[0][0] == 0:
            return (
                "There is no active statistical threshold configuration, so "
                "I can't identify sustained low- or high-water periods."
            )

        periods = [row for row in data if row[1] is not None]
        if not periods:
            return (
                "I found no recorded low- or high-water period lasting at "
                f"least {MIN_PROLONGED_PERIOD_MINUTES // 60} hour. I group "
                "consecutive telemetry samples only when they are no more "
                f"than {THRESHOLD_PERIOD_GAP_MINUTES} minutes apart."
            )

        lines = []
        for _, period_type, period_start, period_end, sample_count, duration in periods:
            duration_hours = duration / 60
            lines.append(
                f"- {period_type.lower()} period: "
                f"{period_start:%B %d, %Y %H:%M} UTC to "
                f"{period_end:%B %d, %Y %H:%M} UTC; "
                f"{duration_hours:.1f} hours across {count(sample_count)} "
                "recorded samples"
            )
        return (
            "The longest recorded threshold periods were:\n"
            + "\n".join(lines)
            + f"\nI count consecutive telemetry samples at or beyond a "
            "statistical warning band, splitting a period when readings return "
            f"inside the bands or the sample gap exceeds "
            f"{THRESHOLD_PERIOD_GAP_MINUTES} minutes. Only periods lasting at "
            f"least {MIN_PROLONGED_PERIOD_MINUTES // 60} hour are listed. "
            "These are historical records, not a live status or an engineering "
            "or power-generation limit."
        )

    if intent == "risk_status":
        if data is None:
            return (
                "There are no stored telemetry readings to compare with the "
                "configured alert thresholds."
            )
        observed_at, level, low_critical, low_warning, high_warning, high_critical, configured_at, source_file = data
        answer = (
            f"The latest stored telemetry reading was {measurement(level)} on "
            f"{observed_at:%B %d, %Y at %H:%M} UTC. This is not a live reading. "
        )
        if low_critical is None:
            return answer + "There is no active alert-threshold configuration for this station."

        if level <= low_critical:
            assessment = "at or below the configured critical-low band"
        elif level <= low_warning:
            assessment = "within the configured low-warning band"
        elif level >= high_critical:
            assessment = "at or above the configured critical-high band"
        elif level >= high_warning:
            assessment = "within the configured high-warning band"
        else:
            assessment = "between the configured low- and high-warning bands"

        source_note = (
            f" The thresholds were configured from {source_file}."
            if source_file
            else ""
        )
        return (
            answer
            + f"Relative to the configured bands, it is {assessment}. "
            + f"Thresholds: critical low {measurement(low_critical)}, "
            + f"low warning {measurement(low_warning)}, high warning "
            + f"{measurement(high_warning)}, critical high "
            + f"{measurement(high_critical)}."
            + source_note
            + " These are statistical alert thresholds, not engineering or "
            "power-generation limits. An open alert can refer to an earlier "
            "reading and may remain open until it is resolved."
        )

    if intent == "alert_summary":
        if not data:
            return "There are no alert records for this station in the reporting data."
        total_alerts = sum(row[3] for row in data)
        status_counts = {}
        for row in data:
            status_counts[row[2]] = status_counts.get(row[2], 0) + row[3]
        status_summary = ", ".join(
            f"{count(alert_count)} {status.lower()}"
            for status, alert_count in sorted(status_counts.items())
        )
        lines = []
        for (
            alert_type, severity, status, alert_count, first_created,
            last_created, avg_resolution_minutes
        ) in data:
            line = (
                f"- {alert_type.replace('_', ' ').lower()} ({severity.lower()}, "
                f"{status.lower()}): {count(alert_count)}; recorded from "
                f"{first_created:%B %d, %Y} through {last_created:%B %d, %Y}"
            )
            if avg_resolution_minutes is not None:
                average_hours = avg_resolution_minutes / 60
                average_duration = (
                    f"{average_hours / 24:.1f} days"
                    if average_hours >= 24
                    else f"{average_hours:.1f} hours"
                )
                line += f"; average resolution time {average_duration}"
            lines.append(line)
        return (
            f"The reporting data contains {count(total_alerts)} alert records: "
            f"{status_summary}.\n"
            + "\n".join(lines)
            + "\nAn open alert is an unresolved event record, not proof that "
            "the latest reading is still beyond its threshold."
        )

    if intent == "forecast_threshold_check":
        if not data:
            return (
                "There are no stored monthly forecasts to compare with alert "
                "thresholds. Forecasts are not generated by this question."
            )
        if data[0][8] is None:
            return (
                "There are stored monthly forecasts, but no active alert "
                "thresholds to compare them with."
            )

        lines = []
        for (
            method, target_at, predicted, lower, upper, confidence,
            _training_end, _created_at, low_critical, low_warning,
            high_warning, high_critical
        ) in data:
            if predicted <= low_critical:
                assessment = "point estimate is at or below critical low"
            elif predicted <= low_warning:
                assessment = "point estimate is within the low-warning band"
            elif predicted >= high_critical:
                assessment = "point estimate is at or above critical high"
            elif predicted >= high_warning:
                assessment = "point estimate is within the high-warning band"
            else:
                assessment = "point estimate is between the warning bands"

            interval_notes = []
            if lower is not None and lower <= low_critical:
                interval_notes.append("nominal lower bound reaches critical low")
            elif lower is not None and lower <= low_warning and predicted > low_warning:
                interval_notes.append("nominal lower bound reaches low warning")
            if upper is not None and upper >= high_critical:
                interval_notes.append("nominal upper bound reaches critical high")
            elif upper is not None and upper >= high_warning and predicted < high_warning:
                interval_notes.append("nominal upper bound reaches high warning")
            if interval_notes:
                assessment += "; " + ", ".join(interval_notes)

            interval = (
                f"{measurement(lower)} to {measurement(upper)}"
                if lower is not None and upper is not None
                else "not recorded"
            )
            confidence_text = (
                f", {confidence:g}% nominal interval"
                if confidence is not None
                else ""
            )
            lines.append(
                f"- {method}, {target_at:%B %Y}: predicted "
                f"{measurement(predicted)} (bounds {interval}{confidence_text}); "
                f"{assessment}"
            )
        latest_training_end = max(row[6] for row in data)
        latest_run_created = max(row[7] for row in data)
        return (
            "Stored monthly forecasts compared with configured statistical "
            "alert bands:\n"
            + "\n".join(lines)
            + f"\nLatest forecast run: {latest_run_created:%B %d, %Y at %H:%M} UTC; "
            + f"training data through {latest_training_end:%B %Y}. "
            + "These are model estimates, not live readings or guarantees. "
            + "Targets for months that have already passed are historical "
            "projections, not current measurements. "
            + "The alert bands are not engineering or power-generation limits; "
            + "this comparison cannot determine whether water is sufficient "
            "for electricity generation."
        )

    if intent == "operations_brief":
        sections = ["Lake Burera operational brief (stored database data):"]
        if data["current"]:
            sections.append(
                "Latest readings:\n"
                + format_answer("current_conditions", data["current"])
            )
        if data["risk"] is not None:
            sections.append(
                "Threshold context:\n"
                + format_answer("risk_status", data["risk"])
            )
        sections.append(
            "Alert records:\n"
            + format_answer("alert_summary", data["alerts"])
        )
        sections.append(
            "Latest import:\n"
            + format_answer("latest_import", data["latest_import"])
        )
        sections.append(
            "Rejection reasons:\n"
            + format_answer("rejection_reasons", data["rejection_reasons"])
        )
        sections.append(
            "Monitoring coverage:\n"
            + format_answer("monitoring_gaps", data["monitoring"])
        )
        sections.append(
            "Forecast accuracy:\n"
            + format_answer("forecast_comparison", data["forecast_accuracy"])
        )
        sections.append(
            "Saved forecast comparison:\n"
            + format_answer(
                "forecast_threshold_check",
                data["forecasts"],
            )
        )
        sections.append(
            "Planning boundary: this is a summary, not an operating "
            "recommendation. The database has no rainfall, power-generation, "
            "or engineering operating-limit data."
        )
        return "\n\n".join(sections)

    if intent == "forecast_comparison":
        if not data:
            return (
                "There aren't any completed forecast comparisons yet. "
                "Run the forecast comparison first, then ask again."
            )
        best = min(data, key=lambda row: row[3])
        lines = [
            f"- {method}: MAE {measurement(mae)}, RMSE {measurement(rmse)}, "
            f"MAPE {percentage(mape)} "
            f"({count(training_count)} training months)"
            for method, training_count, mae, rmse, mape, _ in data
        ]
        return (
            "Here's the latest forecast comparison:\n"
            + "\n".join(lines)
            + f"\n{best[0]} had the lower RMSE in this comparison. "
            "Lower MAE and RMSE mean smaller errors in metres."
        )

    if intent == "forecast_values":
        if not data:
            return (
                "There are no stored monthly forecast values for this station. "
                "Run a forecast comparison first, then ask again."
            )

        latest_observed = data[0][8]
        latest_observed_text = (
            f"{latest_observed:%B %d, %Y at %H:%M} UTC"
            if latest_observed is not None
            else "not available"
        )
        lines = []
        for (
            method, target_at, predicted, lower, upper, confidence,
            _training_end, _created_at, _latest_observed
        ) in data:
            interval = (
                f"{confidence:g}% nominal interval"
                if confidence is not None
                else "interval not recorded"
            )
            lines.append(
                f"- {method}: {target_at:%B %Y} predicted "
                f"{measurement(predicted)} "
                f"(range {measurement(lower)} to {measurement(upper)}; "
                f"{interval})"
            )
        latest_training_end = max(row[6] for row in data)
        latest_run_created = max(row[7] for row in data)
        return (
            "Here are the latest stored monthly forecast values:\n"
            + "\n".join(lines)
            + f"\nThe latest run was generated on "
            f"{latest_run_created:%B %d, %Y at %H:%M} UTC and used telemetry "
            f"through "
            f"{latest_training_end:%B %Y}. The latest available telemetry "
            f"reading is {latest_observed_text}. These are stored model "
            "estimates, not live readings; targets that have already passed "
            "are historical projections. The bounds are nominal model "
            "intervals, not calibrated or guaranteed limits, may extend below "
            "zero, and do not indicate power-generation limits."
        )

    if intent == "open_alerts":
        if not data:
            return "There are no open alerts for this station in the reporting data."
        return "Here are the most recent open alerts (up to 20):\n" + "\n".join(
            f"- {severity} {alert_type.replace('_', ' ').lower()}, "
            f"{created_at:%B %d, %Y at %H:%M}: "
            f"{alert_detail(alert_type, severity, message)}"
            for severity, alert_type, message, created_at in data
        )

    if intent == "alert_history":
        if not data:
            return "There are no alert records for this station in the reporting data."
        return "Here are the most recent alert records (up to 20):\n" + "\n".join(
            f"- {severity} {alert_type.replace('_', ' ').lower()} "
            f"({status.lower()}), created {created_at:%B %d, %Y at %H:%M}"
            + (
                f", resolved {resolved_at:%B %d, %Y at %H:%M}"
                if resolved_at is not None
                else ""
            )
            + f": {alert_detail(alert_type, severity, message)}"
            for severity, alert_type, status, message, created_at, resolved_at in data
        )

    raise ValueError("Unsupported answer intent.")


def main():
    question = input("Ask a question about Lake Burera data: ").strip()
    if not question:
        raise ValueError("A question is required.")

    intent = classify_question(question)
    if intent["intent"] in {
        "unsupported",
        "capabilities",
        "daily_forecast_unavailable",
        "needs_year",
        "needs_year_range",
        "needs_extreme",
        "needs_period",
    }:
        print("\n" + format_answer(intent["intent"], None))
        return

    if not all([DB_USER, DB_PASSWORD, DB_DSN]):
        raise ValueError("Missing Oracle connection settings in Lake-Burera-System/.env")

    username = APP_USERNAME or input("Application username: ").strip()
    app_password = getpass.getpass("Application password: ")

    connection = None
    cursor = None
    try:
        connection = oracledb.connect(
            user=DB_USER,
            password=DB_PASSWORD,
            dsn=DB_DSN
        )
        cursor = connection.cursor()
        cursor.callfunc(
            "PKG_SECURITY.LOGIN",
            oracledb.NUMBER,
            [username, app_password]
        )
        connection.commit()

        cursor.execute("SET TRANSACTION READ ONLY")
        cursor.callproc(
            "PKG_SECURITY.REQUIRE_ANY_ROLE",
            ["ADMIN", "ANALYST", "OPERATOR", "VIEWER"]
        )

        results = query_view(
            cursor,
            intent["intent"],
            year=intent["year"],
            start_year=intent["start_year"],
            end_year=intent["end_year"],
            extreme=intent["extreme"],
            period=intent["period"],
        )
        connection.commit()
        cursor.callproc("PKG_SECURITY.LOGOUT")
        connection.commit()
        print(
            "\n"
            + format_answer(
                intent["intent"],
                results,
                year=intent["year"],
                start_year=intent["start_year"],
                end_year=intent["end_year"],
                extreme=intent["extreme"],
                period=intent["period"],
            )
        )
    except Exception as error:
        print(f"\nASK SYSTEM ERROR: {error}", file=sys.stderr)
        raise
    finally:
        if cursor:
            cursor.close()
        if connection:
            connection.close()


if __name__ == "__main__":
    main()
