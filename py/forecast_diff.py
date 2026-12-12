"""Differential test: recompute both forecast methods and their backtest in
Python, independently of forecast_pkg, and compare with what it stored.

    uv run forecast_diff.py     (after forecast_pkg.refresh, e.g. app.officer_forecast)
"""

import os
import statistics
import sys

import oracledb

conn = oracledb.connect(
    user="umuganda",
    password=os.environ.get("UMUGANDA_PASSWORD", "umuganda_app"),
    dsn=os.environ.get("UMUGANDA_DSN", "localhost:1522/FREEPDB1"),
)
cur = conn.cursor()
cur.execute("""SELECT district_id, month, attended / expected FROM v_attendance_rate
               WHERE area_level = 'DISTRICT' AND expected > 0 ORDER BY district_id, month""")
series: dict[int, list[float]] = {}
for d, _m, r in cur:
    series.setdefault(d, []).append(float(r))


def clamp(x: float) -> float:
    return min(1.0, max(0.0, x))


def linear(r: list[float]) -> float:
    if len(r) < 2:
        return clamp(r[-1])
    fit = statistics.linear_regression(range(1, len(r) + 1), r)  # independent least squares
    return clamp(fit.intercept + fit.slope * (len(r) + 1))


def ma3(r: list[float]) -> float:
    return clamp(statistics.fmean(r[-3:]))


cur.execute(
    """SELECT district_id, linear_rate, ma3_rate, linear_mae, ma3_mae, chosen_method FROM attendance_forecast"""
)
stored = {row[0]: row[1:] for row in cur}
worst, checked, wrong = 0.0, 0, []
for d, r in series.items():
    lin_err = [abs(linear(r[:t]) - r[t]) for t in range(3, len(r))]
    ma_err = [abs(ma3(r[:t]) - r[t]) for t in range(3, len(r))]
    mine = (
        linear(r),
        ma3(r),
        statistics.fmean(lin_err) if lin_err else None,
        statistics.fmean(ma_err) if ma_err else None,
    )
    theirs = stored[d]
    for a, b in zip(mine, theirs[:4]):
        if a is None or b is None:
            if (a is None) != (b is None):
                wrong.append((d, a, b))
            continue
        worst = max(worst, abs(a - float(b)))
        checked += 1
    choice = "LINEAR" if lin_err and statistics.fmean(lin_err) < statistics.fmean(ma_err) else "MA3"
    if choice != theirs[4]:
        wrong.append((d, choice, theirs[4]))
print(
    f"{len(series)} districts, {checked} numbers compared, largest difference {worst:.2e}, "
    f"{len(wrong)} disagreements"
)
sys.exit(1 if wrong or worst > 1e-9 else 0)
