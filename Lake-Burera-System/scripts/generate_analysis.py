import getpass
import html
import os
from pathlib import Path

import oracledb
from dotenv import load_dotenv


PROJECT_DIR = Path(__file__).resolve().parents[1]
OUTPUT_FILE = PROJECT_DIR / "reports" / "analysis.html"
load_dotenv(PROJECT_DIR / ".env")

DB_USER = os.getenv("ORACLE_USER")
DB_PASSWORD = os.getenv("ORACLE_PASSWORD")
DB_DSN = os.getenv("ORACLE_DSN")
STATION_CODE = "294702"


def fetch_analysis(cursor):
    cursor.execute("""
        SELECT month_start, reading_count, average_level_m,
               minimum_level_m, maximum_level_m
        FROM V_MONTHLY_WATER_LEVELS
        WHERE station_code = :station_code
          AND source_type = 'TELEMETRY'
        ORDER BY month_start
    """, station_code=STATION_CODE)
    monthly = cursor.fetchall()

    cursor.execute("""
        SELECT EXTRACT(MONTH FROM month_start) calendar_month,
               ROUND(AVG(average_level_m), 4) average_level_m,
               COUNT(*) months_observed
        FROM V_MONTHLY_WATER_LEVELS
        WHERE station_code = :station_code
          AND source_type = 'TELEMETRY'
        GROUP BY EXTRACT(MONTH FROM month_start)
        ORDER BY calendar_month
    """, station_code=STATION_CODE)
    seasonal = cursor.fetchall()

    cursor.execute("""
        SELECT source_type, SUM(staged_records), SUM(accepted_records),
               SUM(rejected_records), SUM(missing_value_records)
        FROM V_IMPORT_QUALITY
        GROUP BY source_type
        ORDER BY source_type
    """)
    quality = cursor.fetchall()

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
    forecasts = cursor.fetchall()

    return monthly, seasonal, quality, forecasts


def svg_line_chart(title, labels, values):
    width = 1000
    height = 380
    left = 75
    right = 25
    top = 50
    bottom = 65
    plot_width = width - left - right
    plot_height = height - top - bottom

    if not values:
        return f"<p>No values available for {html.escape(title.lower())}.</p>"

    minimum = float(min(values))
    maximum = float(max(values))
    span = maximum - minimum or 1.0
    coordinates = []
    for index, value in enumerate(values):
        x = left + (plot_width * index / max(len(values) - 1, 1))
        y = top + plot_height * (maximum - float(value)) / span
        coordinates.append((x, y))

    points = " ".join(f"{x:.1f},{y:.1f}" for x, y in coordinates)
    label_indexes = sorted(set([0, len(labels) // 2, len(labels) - 1]))
    x_labels = "".join(
        f'<text x="{coordinates[i][0]:.1f}" y="{height - 24}" '
        f'text-anchor="middle">{html.escape(labels[i])}</text>'
        for i in label_indexes
    )
    y_labels = "".join(
        f'<text x="{left - 10}" y="{top + plot_height * i / 4 + 5:.1f}" '
        f'text-anchor="end">{maximum - span * i / 4:.2f}</text>'
        for i in range(5)
    )
    grid = "".join(
        f'<line x1="{left}" y1="{top + plot_height * i / 4:.1f}" '
        f'x2="{width - right}" y2="{top + plot_height * i / 4:.1f}" '
        'class="grid"/>'
        for i in range(5)
    )
    return (
        f'<svg viewBox="0 0 {width} {height}" role="img" '
        f'aria-label="{html.escape(title)}">'
        f'<text x="{left}" y="28" class="chart-title">{html.escape(title)}</text>'
        f'{grid}{y_labels}{x_labels}'
        f'<polyline points="{points}" class="line"/>'
        f'<text x="{left}" y="{height - 5}" class="axis-label">Month</text>'
        f'<text x="16" y="{top + plot_height / 2:.1f}" '
        'transform="rotate(-90 16 210)" class="axis-label">Water level (m)</text>'
        '</svg>'
    )


def svg_bar_chart(title, rows):
    width = 1000
    height = 380
    left = 75
    right = 25
    top = 50
    bottom = 70
    plot_width = width - left - right
    plot_height = height - top - bottom

    if not rows:
        return f"<p>No values available for {html.escape(title.lower())}.</p>"

    maximum = float(max(row[1] for row in rows)) or 1.0
    gap = 12
    bar_width = (plot_width - gap * (len(rows) - 1)) / len(rows)
    bars = []
    labels = []

    for index, (month_number, value, observations) in enumerate(rows):
        x = left + index * (bar_width + gap)
        bar_height = plot_height * float(value) / maximum
        y = top + plot_height - bar_height
        month_label = str(int(month_number))
        bars.append(
            f'<rect x="{x:.1f}" y="{y:.1f}" width="{bar_width:.1f}" '
            f'height="{bar_height:.1f}" class="bar">'
            f'<title>Month {month_label}: {value} m, {observations} months</title>'
            '</rect>'
        )
        labels.append(
            f'<text x="{x + bar_width / 2:.1f}" y="{height - 24}" '
            f'text-anchor="middle">{month_label}</text>'
        )

    grid = "".join(
        f'<line x1="{left}" y1="{top + plot_height * i / 4:.1f}" '
        f'x2="{width - right}" y2="{top + plot_height * i / 4:.1f}" '
        'class="grid"/>'
        for i in range(5)
    )
    return (
        f'<svg viewBox="0 0 {width} {height}" role="img" '
        f'aria-label="{html.escape(title)}">'
        f'<text x="{left}" y="28" class="chart-title">{html.escape(title)}</text>'
        f'{grid}{"".join(bars)}{"".join(labels)}'
        f'<text x="{left}" y="{height - 5}" class="axis-label">Calendar month</text>'
        '<text x="16" y="210" transform="rotate(-90 16 210)" '
        'class="axis-label">Mean monthly average (m)</text>'
        '</svg>'
    )


def create_findings(monthly, seasonal, quality, forecasts):
    findings = []

    total_staged = sum(row[1] or 0 for row in quality)
    total_rejected = sum(row[3] or 0 for row in quality)
    total_missing = sum(row[4] or 0 for row in quality)
    if total_staged:
        findings.append(
            f"The imports contain {total_staged:,} staged records. "
            f"{total_rejected:,} were rejected and {total_missing:,} records "
            f"were classified with missing values."
        )

    if seasonal:
        highest = max(seasonal, key=lambda row: row[1])
        lowest = min(seasonal, key=lambda row: row[1])
        findings.append(
            f"Calendar month {int(highest[0])} has the highest mean monthly "
            f"average ({highest[1]} m), while month {int(lowest[0])} has the "
            f"lowest ({lowest[1]} m) in the available telemetry."
        )

    if len(monthly) >= 24:
        early = sum(float(row[2]) for row in monthly[:12]) / 12
        recent = sum(float(row[2]) for row in monthly[-12:]) / 12
        difference = recent - early
        direction = "increased" if difference > 0 else "decreased"
        findings.append(
            f"The mean of the latest 12 available monthly averages {direction} by "
            f"{abs(difference):.4f} m compared with the first 12 available months "
            f"({early:.4f} m to {recent:.4f} m)."
        )

    if forecasts:
        best = min(forecasts, key=lambda row: row[3])
        findings.append(
            f"The latest backtests show {best[0]} with the lower RMSE "
            f"({best[3]} m) among the stored methods."
        )

    return findings


def render_page(monthly, seasonal, quality, forecasts):
    monthly_labels = [row[0].strftime("%Y-%m") for row in monthly]
    monthly_values = [row[2] for row in monthly]
    findings = create_findings(monthly, seasonal, quality, forecasts)

    quality_rows = "".join(
        "<tr>"
        + "".join(f"<td>{html.escape(str(value if value is not None else 'n/a'))}</td>"
                  for value in row)
        + "</tr>"
        for row in quality
    )
    forecast_rows = "".join(
        "<tr>"
        + "".join(f"<td>{html.escape(str(value if value is not None else 'n/a'))}</td>"
                  for value in row)
        + "</tr>"
        for row in forecasts
    )
    finding_list = "".join(f"<li>{html.escape(item)}</li>" for item in findings)

    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Lake Burera data analysis</title>
<style>
body {{ font: 16px/1.5 system-ui, sans-serif; margin: 2rem auto; max-width: 1100px;
       padding: 0 1rem; color: #17212b; }}
h1, h2 {{ color: #145374; }}
section {{ margin: 2rem 0; }}
svg {{ width: 100%; background: #fff; border: 1px solid #d5e0e7; }}
.grid {{ stroke: #e4ebef; stroke-width: 1; }}
.line {{ fill: none; stroke: #168aad; stroke-width: 3; }}
.bar {{ fill: #52b69a; }}
.chart-title {{ font-size: 18px; font-weight: 600; fill: #145374; }}
text {{ font-size: 12px; fill: #425563; }}
.axis-label {{ font-size: 13px; }}
table {{ border-collapse: collapse; width: 100%; }}
th, td {{ border: 1px solid #d5e0e7; padding: .5rem; text-align: left; }}
th {{ background: #eaf4f4; }}
</style>
</head>
<body>
<h1>Lake Burera water-level analysis</h1>
<p>Station {STATION_CODE}. Charts and findings are generated from Oracle reporting views.</p>
<section><h2>Findings from the current database</h2><ul>{finding_list}</ul></section>
<section><h2>Telemetry monthly trend</h2>
{svg_line_chart("Monthly average water level", monthly_labels, monthly_values)}
</section>
<section><h2>Seasonal pattern</h2>
{svg_bar_chart("Average level by calendar month", seasonal)}
</section>
<section><h2>Import quality</h2>
<table><thead><tr><th>Source</th><th>Staged</th><th>Accepted</th>
<th>Rejected</th><th>Missing</th></tr></thead><tbody>{quality_rows}</tbody></table>
</section>
<section><h2>Forecast comparison</h2>
<table><thead><tr><th>Method</th><th>Training months</th><th>MAE</th>
<th>RMSE</th><th>MAPE</th><th>Created</th></tr></thead>
<tbody>{forecast_rows}</tbody></table>
</section>
</body>
</html>
"""


def main():
    if not all([DB_USER, DB_PASSWORD, DB_DSN]):
        raise ValueError("Missing Oracle connection settings in Lake-Burera-System/.env")

    username = os.getenv("APP_USERNAME") or input("Application username: ").strip()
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
        monthly, seasonal, quality, forecasts = fetch_analysis(cursor)
        page = render_page(monthly, seasonal, quality, forecasts)
        connection.commit()
        cursor.callproc("PKG_SECURITY.LOGOUT")
        connection.commit()

        OUTPUT_FILE.parent.mkdir(parents=True, exist_ok=True)
        OUTPUT_FILE.write_text(page, encoding="utf-8")
        print(f"Analysis written to {OUTPUT_FILE}")
    finally:
        if cursor:
            cursor.close()
        if connection:
            connection.close()


if __name__ == "__main__":
    main()
