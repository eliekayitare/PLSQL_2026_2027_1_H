"""Reproduce descriptive findings and the small forecasting comparison."""
from __future__ import annotations

import json
import hashlib
from pathlib import Path

import numpy as np
import pandas as pd


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "data" / "raw" / "AWS_Honeypot_marx-geo.csv"
OUTPUT = ROOT / "data" / "analysis_summary.json"


def ranked_counts(series: pd.Series, total: int, limit: int = 10) -> list[dict[str, object]]:
    counts = series.value_counts(dropna=False).head(limit)
    return [
        {"label": "Unknown" if pd.isna(label) else str(label),
         "count": int(count), "share_pct": round(100 * int(count) / total, 2)}
        for label, count in counts.items()
    ]


def score(actual: pd.Series, predicted: pd.Series) -> dict[str, float]:
    errors = (actual - predicted).dropna()
    return {
        "mae": round(float(errors.abs().mean()), 3),
        "rmse": round(float(np.sqrt((errors ** 2).mean())), 3),
    }


def main() -> None:
    if not SOURCE.exists():
        raise FileNotFoundError(f"Copy the original Kaggle CSV to {SOURCE}")

    raw = pd.read_csv(SOURCE)
    original_rows, original_columns = raw.shape
    total = len(raw)
    extra_col = "Unnamed: 15"
    if extra_col not in raw.columns:
        raise ValueError("Expected the source file's trailing unnamed column was not found.")

    exact_duplicates = int(raw.duplicated().sum())
    missing_before = {str(k): int(v) for k, v in raw.isna().sum().items()}
    shifted = raw[extra_col].notna()
    shifted_count = int(shifted.sum())

    # The 83 unquoted Washington, D.C. strings split one text value across two
    # CSV fields, moving the postal code, coordinates, and final longitude over.
    known_shift = shifted & raw["locale"].fillna("").str.strip().str.upper().eq("WASHINGTON") & \
                  raw["localeabbr"].fillna("").str.strip().str.upper().eq("D.C.")
    known_shift_count = int(known_shift.sum())
    unexpected_shift_count = shifted_count - known_shift_count
    if unexpected_shift_count:
        raise ValueError(f"Found {unexpected_shift_count} unrecognized trailing-field rows; inspect before using findings.")

    clean = raw.copy()
    rows = clean.loc[known_shift].copy()
    clean.loc[known_shift, "locale"] = rows["locale"].fillna("").str.strip() + ", " + rows["localeabbr"].fillna("").str.strip()
    clean.loc[known_shift, "localeabbr"] = rows["postalcode"]
    clean.loc[known_shift, "postalcode"] = rows["latitude"].astype("string")
    clean.loc[known_shift, "latitude"] = rows["longitude"]
    clean.loc[known_shift, "longitude"] = rows[extra_col]

    event_time = pd.to_datetime(clean["datetime"], format="%m/%d/%y %H:%M", errors="coerce")
    invalid_datetime = int(event_time.isna().sum())
    protocols = clean["proto"].astype("string").str.strip().str.upper()
    valid_protocols = {"TCP", "UDP", "ICMP"}
    invalid_protocol_count = int((~protocols.isin(valid_protocols)).sum())

    def valid_ipv4(value: object) -> bool:
        if pd.isna(value):
            return False
        parts = str(value).split(".")
        return len(parts) == 4 and all(part.isdigit() and 0 <= int(part) <= 255 for part in parts)

    invalid_ip_count = int((~clean["srcstr"].map(valid_ipv4)).sum())
    source_integer = pd.to_numeric(clean["src"], errors="coerce")
    invalid_source_integer = int(source_integer.isna().sum() + ((source_integer < 0) | (source_integer > 4294967295)).sum())
    source_ports = pd.to_numeric(clean["spt"], errors="coerce")
    destination_ports = pd.to_numeric(clean["dpt"], errors="coerce")
    invalid_ports = int(
        (((source_ports < 0) | (source_ports > 65535) | (source_ports % 1 != 0)) & source_ports.notna()).sum()
        + (((destination_ports < 0) | (destination_ports > 65535) | (destination_ports % 1 != 0)) & destination_ports.notna()).sum()
    )

    latitude = pd.to_numeric(clean["latitude"], errors="coerce")
    longitude = pd.to_numeric(clean["longitude"], errors="coerce")
    invalid_latitude = int(((latitude.abs() > 90) & latitude.notna()).sum())
    invalid_longitude = int(((longitude.abs() > 180) & longitude.notna()).sum())
    missing_after = {str(k): int(v) for k, v in clean.isna().sum().items()}

    country_codes = clean["cc"].astype("string").str.strip().str.upper().replace("", pd.NA)
    country_names = clean["country"].astype("string").str.strip().replace("", pd.NA)
    country_names = country_names.fillna(country_codes.map(
        clean.assign(_code=country_codes, _name=country_names).dropna(subset=["_code", "_name"])
             .groupby("_code")["_name"].agg(lambda x: x.iloc[0]).to_dict()
    ))
    country_names = country_names.fillna("Unknown country")
    type_labels = clean["type"].map(lambda x: "UNKNOWN" if pd.isna(x) else f"TYPE_{int(x)}")

    country_counts = ranked_counts(country_names, total, 10)
    host_counts = ranked_counts(clean["host"], total, 10)
    protocol_counts = ranked_counts(protocols, total, 10)
    type_counts = ranked_counts(type_labels, total, 10)
    source_ip_counts = ranked_counts(clean["srcstr"], total, 10)
    port_labels = destination_ports.map(lambda x: "Not recorded" if pd.isna(x) else str(int(x)))
    destination_port_counts = ranked_counts(port_labels, total, 10)
    protocol_port = clean.assign(_protocol=protocols, _dpt=port_labels).groupby(["_protocol", "_dpt"]).size()
    protocol_port = protocol_port.sort_values(ascending=False).head(10)
    protocol_port_counts = [
        {"label": f"{protocol} / {port}", "count": int(count), "share_pct": round(100 * int(count) / total, 2)}
        for (protocol, port), count in protocol_port.items()
    ]

    daily = pd.Series(1, index=event_time.dropna().dt.normalize()).groupby(level=0).sum().sort_index()
    calendar = pd.date_range(daily.index.min(), daily.index.max(), freq="D")
    daily = daily.reindex(calendar, fill_value=0).astype(float)
    split = max(14, int(len(daily) * 0.80))
    holdout_days = daily.index[split:]
    naive = daily.shift(1)
    moving7 = daily.shift(1).rolling(7, min_periods=1).mean()
    scores = {
        "last_day_naive": score(daily.loc[holdout_days], naive.loc[holdout_days]),
        "trailing_7_day_mean": score(daily.loc[holdout_days], moving7.loc[holdout_days]),
    }
    chosen = min(scores, key=lambda method: scores[method]["mae"])
    next_value = float(daily.iloc[-1]) if chosen == "last_day_naive" else float(daily.tail(7).mean())
    warning_threshold = float(daily.iloc[:split].quantile(0.90))

    weekdays = event_time.dropna().dt.day_name().value_counts()
    hours = event_time.dropna().dt.hour.value_counts()
    summary = {
        "dataset": {
            "source": "Kaggle: casimian2000/aws-honeypot-attack-data",
            "file": SOURCE.name,
            "license": "CC0: Public Domain",
            "source_rows": original_rows,
            "source_columns": original_columns,
            "source_file_size_mb": round(SOURCE.stat().st_size / 1_000_000, 2),
            "source_sha256": hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
            "first_event": event_time.min().isoformat(sep=" "),
            "last_event": event_time.max().isoformat(sep=" "),
            "exact_duplicate_rows_after_first_occurrence": exact_duplicates,
            "exact_duplicate_share_pct": round(100 * exact_duplicates / total, 2),
            "unique_source_ips": int(clean["srcstr"].nunique()),
            "unique_hosts": int(clean["host"].nunique()),
            "unique_country_codes": int(country_codes.nunique()),
        },
        "quality": {
            "missing_before": missing_before,
            "missing_after_targeted_repair": missing_after,
            "trailing_field_nonblank_rows": shifted_count,
            "washington_dc_rows_repaired": known_shift_count,
            "unexpected_trailing_field_rows": unexpected_shift_count,
            "invalid_datetime_rows": invalid_datetime,
            "invalid_protocol_rows": invalid_protocol_count,
            "invalid_source_ip_rows": invalid_ip_count,
            "invalid_numeric_source_ip_rows": invalid_source_integer,
            "invalid_port_values": invalid_ports,
            "out_of_range_latitude_after_repair": invalid_latitude,
            "out_of_range_longitude_after_repair": invalid_longitude,
            "missing_event_type_rows_normalized_to_unknown": int(clean["type"].isna().sum()),
            "missing_source_port_rows_kept_null": int(source_ports.isna().sum()),
            "missing_destination_port_rows_kept_null": int(destination_ports.isna().sum()),
        },
        "top_countries": country_counts,
        "top_hosts": host_counts,
        "protocols": protocol_counts,
        "event_types": type_counts,
        "source_ips": source_ip_counts,
        "destination_ports": destination_port_counts,
        "protocol_destination_ports": protocol_port_counts,
        "time": {
            "calendar_days": len(daily),
            "nonzero_days": int((daily > 0).sum()),
            "daily_mean": round(float(daily.mean()), 2),
            "daily_median": round(float(daily.median()), 2),
            "peak_day": daily.idxmax().date().isoformat(),
            "peak_day_count": int(daily.max()),
            "busiest_weekday": str(weekdays.index[0]),
            "busiest_hour_source_time": int(hours.index[0]),
            "source_timezone": "not specified in the CSV",
            "daily_series": [
                {"date": day.date().isoformat(), "count": int(count)}
                for day, count in daily.items()
            ],
        },
        "prediction": {
            "target": "next calendar day's incident observation count",
            "last_observed_day": daily.index.max().date().isoformat(),
            "forecast_date": (daily.index.max() + pd.Timedelta(days=1)).date().isoformat(),
            "chronological_split_train_days": split,
            "chronological_split_test_days": len(holdout_days),
            "test_period_start": holdout_days.min().date().isoformat(),
            "test_period_end": holdout_days.max().date().isoformat(),
            "methods": scores,
            "selected_method": chosen,
            "forecast_value": round(next_value, 2),
            "last_day_baseline": float(daily.iloc[-1]),
            "training_90th_percentile_warning_threshold": round(warning_threshold, 2),
            "warning_triggered": bool(next_value > warning_threshold),
        },
    }
    OUTPUT.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
