"""Answers the proposal's six questions with charts and writes the findings.

    uv run report.py            -> docs/charts/*.png and docs/answers.md

Reads only views and result tables. Attendance, tasks, materials and
challenges are generated (see sql/generator), so every chart says so; the
data-quality findings come from the real source files.
"""

from __future__ import annotations

import os
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import oracledb

DSN = os.environ.get("UMUGANDA_DSN", "localhost:1522/FREEPDB1")
USER = os.environ.get("UMUGANDA_USER", "umuganda")
PW = os.environ.get("UMUGANDA_PASSWORD", "umuganda_app")
OUT = Path(__file__).resolve().parent.parent / "docs"
CHARTS = OUT / "charts"

# Chart colours (light mode).
BLUE, ORANGE, AQUA = "#257de0", "#f47230", "#00b894"
INK, INK2, GRID = "#191919", "#666666", "#e6e6e6"
WARN = "#d28e05"
SIM_NOTE = "Attendance, tasks, materials and challenges are simulated on the real villages."

plt.rcParams.update(
    {
        "font.family": "DejaVu Sans",
        "font.size": 9,
        "text.color": INK,
        "axes.labelcolor": INK2,
        "axes.edgecolor": GRID,
        "xtick.color": INK2,
        "ytick.color": INK2,
        "axes.spines.top": False,
        "axes.spines.right": False,
        "axes.grid": True,
        "grid.color": GRID,
        "grid.linewidth": 0.6,
        "axes.axisbelow": True,
        "figure.dpi": 140,
    }
)


def q(conn, sql: str, **binds) -> list[tuple]:
    with conn.cursor() as cur:
        cur.execute(sql, binds)
        return cur.fetchall()


def finish(fig, ax, title: str, name: str, note: str = SIM_NOTE) -> str:
    if not ax.get_title(loc="left"):
        ax.set_title(title, loc="left", fontsize=11, fontweight="bold", color=INK, pad=10)
    else:  # the panel has its own subtitle: the chart title goes above the figure
        fig.suptitle(title, x=0.01, ha="left", fontsize=11, fontweight="bold", color=INK)
    fig.text(0.01, 0.01, note, fontsize=7, color=INK2)
    fig.tight_layout(rect=(0, 0.03, 1, 0.97 if fig._suptitle else 1))
    path = CHARTS / f"{name}.png"
    fig.savefig(path)
    plt.close(fig)
    return f"charts/{name}.png"


def hbar(ax, labels, values, color=BLUE, fmt="{:.1f}%"):
    y = range(len(labels))
    ax.barh(y, values, color=color, height=0.62, edgecolor="white", linewidth=1)
    ax.set_yticks(list(y), labels)
    ax.invert_yaxis()
    ax.grid(axis="y", visible=False)
    for i, v in enumerate(values):
        ax.text(v, i, " " + fmt.format(v), va="center", fontsize=7.5, color=INK2)


def main() -> None:
    CHARTS.mkdir(parents=True, exist_ok=True)
    conn = oracledb.connect(user=USER, password=PW, dsn=DSN)
    md: list[str] = []
    add = md.append

    # ------------------------------------------------------------- the data
    load = dict(
        q(
            conn,
            """
        SELECT 'raw', COUNT(*) FROM stg_village UNION ALL
        SELECT 'cells', COUNT(*) FROM cell UNION ALL
        SELECT 'villages', COUNT(*) FROM village UNION ALL
        SELECT 'places', COUNT(*) FROM stg_place UNION ALL
        SELECT 'places_ok', COUNT(*) FROM stg_place WHERE verdict = 'ACCEPTED' UNION ALL
        SELECT 'unnamed', COUNT(*) FROM stg_reject WHERE source = 'PLACES' AND reason = 'place has no name' UNION ALL
        SELECT 'notfound', COUNT(*) FROM stg_reject WHERE source = 'PLACES' AND reason LIKE 'no village named%'""",
        )
    )
    scale = q(
        conn,
        """
        SELECT (SELECT COUNT(*) FROM resident), (SELECT COUNT(DISTINCT village_id) FROM umuganda_session),
               (SELECT COUNT(*) FROM umuganda_session WHERE status = 'CLOSED'), (SELECT COUNT(*) FROM attendance),
               (SELECT MIN(month) FROM v_attendance_rate), (SELECT MAX(month) FROM v_attendance_rate)
          FROM dual""",
    )[0]
    add("# Answers and findings\n")
    add(
        f"Real data: {load['raw']:,} village rows from knowbee/rwanda gave {load['cells']:,} cells and "
        f"{load['villages']:,} villages after cleaning; {load['places']:,} HOTOSM places located "
        f"{load['places_ok']:,} villages.\n"
    )
    add(
        f"Generated on top of them: {scale[0]:,} residents in {scale[1]:,} villages (one per sector, all 30 "
        f"districts), {scale[2]:,} closed sessions and {scale[3]:,} QR scans, "
        f"{scale[4]:%B %Y} to {scale[5]:%B %Y}. Every row went through the PL/SQL packages.\n"
    )

    # ------------------------------------------------------------------ Q1
    nat = q(conn, "SELECT month, rate_pct FROM v_attendance_rate WHERE area_level = 'COUNTRY' ORDER BY month")
    last = scale[5]
    dist = q(
        conn,
        """SELECT district, rate_pct FROM v_attendance_rate
                       WHERE area_level = 'DISTRICT' AND month = :m ORDER BY rate_pct""",
        m=last,
    )
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(10, 4.6), gridspec_kw={"width_ratios": [1.1, 1]})
    a1.plot([r[0] for r in nat], [r[1] for r in nat], color=BLUE, linewidth=2, marker="o", markersize=4)
    a1.set_ylim(0, 100)
    a1.set_ylabel("attendance rate, %")
    for d, v in (nat[0], nat[-1]):
        a1.annotate(f"{v:.1f}%", (d, v), textcoords="offset points", xytext=(0, 8), ha="center", fontsize=8)
    a1.set_title("Rwanda, by month", loc="left", fontsize=9, color=INK2)
    a1.tick_params(axis="x", labelrotation=45)
    shown = dist[:6] + dist[-6:]
    hbar(a2, [d for d, _ in shown], [v for _, v in shown])
    a2.set_xlim(0, 110)
    a2.set_title(f"Lowest and highest districts, {last:%b %Y}", loc="left", fontsize=9, color=INK2)
    c1 = finish(fig, a1, "Q1  Monthly attendance rate", "q1_attendance")
    add("## Q1. Monthly attendance rate by village, cell, sector and district\n")
    add(f"![Q1]({c1})\n")
    add(
        f"Nationally the rate went from {nat[0][1]:.1f}% in {nat[0][0]:%b %Y} to {nat[-1][1]:.1f}% in "
        f"{nat[-1][0]:%b %Y}. In {last:%b %Y} {dist[0][0]} was lowest ({dist[0][1]:.1f}%) and {dist[-1][0]} "
        f"highest ({dist[-1][1]:.1f}%). Every level is in `v_attendance_rate` (GROUP BY ROLLUP), "
        "and officers see their own area with `app.officer_dashboard`.\n"
    )

    # ------------------------------------------------------------------ Q2
    streaks = q(
        conn,
        """SELECT COUNT(DISTINCT resident_id),
                                COUNT(DISTINCT CASE WHEN still_missing = 'Y' AND is_active = 'Y' THEN resident_id END),
                                MAX(missed_in_row) FROM v_missed_streak""",
    )[0]
    lens = q(
        conn,
        """SELECT LEAST(missed_in_row, 8), COUNT(*) FROM v_missed_streak
                       GROUP BY LEAST(missed_in_row, 8) ORDER BY 1""",
    )
    total_res = scale[0]
    fig, ax = plt.subplots(figsize=(7, 3.6))
    ax.bar(
        [str(n) if n < 8 else "8+" for n, _ in lens],
        [c for _, c in lens],
        color=BLUE,
        width=0.62,
        edgecolor="white",
    )
    for i, (_, c) in enumerate(lens):
        ax.text(i, c, f"{c:,}", ha="center", va="bottom", fontsize=7.5, color=INK2)
    ax.set_xlabel("sessions missed in a row")
    ax.set_ylabel("runs of absence")
    ax.grid(axis="x", visible=False)
    c2 = finish(fig, ax, "Q2  Runs of three or more missed sessions", "q2_streaks")
    add("## Q2. Residents who missed three or more sessions in a row\n")
    add(f"![Q2]({c2})\n")
    add(
        f"{streaks[0]:,} residents ({100 * streaks[0] / total_res:.1f}%) had at least one run of 3+ misses; "
        f"{streaks[1]:,} active residents are still in one, the longest being {streaks[2]} sessions. "
        "Names are in `v_missed_streak` (MATCH_RECOGNIZE) and `app.officer_absentees`; the trigger on "
        "closing a session raises an ABSENT_3_IN_A_ROW alert the moment someone reaches three.\n"
    )

    # ------------------------------------------------------------------ Q3
    tasks = q(
        conn,
        """SELECT district, SUM(completed), SUM(planned_tasks) FROM v_task_completion
                        GROUP BY district ORDER BY SUM(completed) / SUM(planned_tasks)""",
    )
    tot = q(conn, "SELECT SUM(completed), SUM(planned_tasks) FROM v_task_completion")[0]
    rainy = q(
        conn,
        """SELECT CASE WHEN TO_CHAR(month, 'MM') IN ('03','04','05','10','11') THEN 'rainy' ELSE 'dry' END,
                              ROUND(100 * SUM(completed) / SUM(planned_tasks), 1)
                         FROM v_task_completion GROUP BY CASE WHEN TO_CHAR(month, 'MM') IN ('03','04','05','10','11')
                         THEN 'rainy' ELSE 'dry' END""",
    )
    rainy = dict(rainy)
    fig, ax = plt.subplots(figsize=(7, 7))
    hbar(ax, [t[0] for t in tasks], [100 * t[1] / t[2] for t in tasks])
    ax.set_xlim(0, 105)
    ax.set_xlabel("planned tasks completed, %")
    c3 = finish(fig, ax, "Q3  Planned tasks completed, by district", "q3_tasks")
    add("## Q3. Planned tasks completed, by district and month\n")
    add(f"![Q3]({c3})\n")
    add(
        f"{int(tot[0]):,} of {int(tot[1]):,} planned tasks were completed ({100 * tot[0] / tot[1]:.1f}%). "
        f"Completion was {rainy.get('dry', 0)}% in dry-season months and {rainy.get('rainy', 0)}% in "
        "rainy-season months (March-May, October-November). Month by month: `v_task_completion`.\n"
    )

    # ------------------------------------------------------------------ Q4
    mats = q(conn, "SELECT material, sessions_using FROM v_material_usage ORDER BY sessions_using DESC")
    short = q(
        conn,
        """SELECT district, SUM(sessions_short) FROM v_material_shortage
                        GROUP BY district ORDER BY 2 DESC FETCH FIRST 10 ROWS ONLY""",
    )
    short_tot = q(
        conn,
        """SELECT COUNT(CASE WHEN qty_requested > qty_allocated THEN 1 END), COUNT(*)
                             FROM session_material""",
    )[0]
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(10, 4.2))
    hbar(a1, [m[0] for m in mats], [m[1] for m in mats], fmt="{:,.0f}")
    a1.set_title("Sessions using each material", loc="left", fontsize=9, color=INK2)
    hbar(a2, [s[0] for s in short], [s[1] for s in short], color=ORANGE, fmt="{:,.0f}")
    a2.set_title("Sessions short of a material, top 10 districts", loc="left", fontsize=9, color=INK2)
    c4 = finish(fig, a1, "Q4  Materials used most, and where shortages occur", "q4_materials")
    add("## Q4. Materials used most, and where shortages occur\n")
    add(f"![Q4]({c4})\n")
    add(
        f"{mats[0][0]} ({mats[0][1]:,} sessions) and {mats[1][0]} ({mats[1][1]:,}) were used most, but the spread "
        f"is narrow (down to {mats[-1][1]:,} for {mats[-1][0]}) because the simulation picks materials evenly; "
        f"with real data this ranking is the useful part. {short_tot[0]:,} of {short_tot[1]:,} "
        f"material lines ({100 * short_tot[0] / short_tot[1]:.1f}%) got less than requested; {short[0][0]} had "
        "the most. Each shortage raised a MATERIAL_SHORTAGE alert (trigger).\n"
    )

    # ------------------------------------------------------------------ Q5
    ch = q(
        conn,
        """SELECT challenge, MAX(national_reports),
                           MIN(district || ' / ' || sector) KEEP (DENSE_RANK FIRST ORDER BY reports DESC)
                           || ' (' || MAX(reports) || CASE WHEN COUNT(CASE WHEN rank_in_challenge = 1 THEN 1 END) > 1
                           THEN ', tied with ' || (COUNT(CASE WHEN rank_in_challenge = 1 THEN 1 END) - 1) || ' more'
                           END || ')'
                      FROM v_challenge_hotspots GROUP BY challenge ORDER BY 2 DESC""",
    )
    fig, ax = plt.subplots(figsize=(7, 3.8))
    hbar(ax, [c[0] for c in ch], [c[1] for c in ch], fmt="{:,.0f}")
    ax.set_xlabel("times reported")
    c5 = finish(fig, ax, "Q5  Challenges reported most often", "q5_challenges")
    add("## Q5. Challenges reported most often, and where\n")
    add(f"![Q5]({c5})\n")
    add("| Challenge | Reports | Most reported in |\n|---|---:|---|")
    for c in ch:
        add(f"| {c[0]} | {c[1]:,} | {c[2]} |")
    add("")

    # ------------------------------------------------------------------ Q6
    fc = q(
        conn,
        """SELECT district, linear_pct, ma3_pct, linear_mae_pts, ma3_mae_pts, chosen_method,
                           forecast_pct, expected_attendees, active_residents, forecast_month, warning
                      FROM v_forecast ORDER BY forecast_pct""",
    )
    wins = sum(1 for f in fc if f[5] == "LINEAR")
    mae = q(
        conn,
        """SELECT ROUND(100 * AVG(ABS(linear_rate - actual_rate)), 2),
                            ROUND(100 * AVG(ABS(ma3_rate - actual_rate)), 2) FROM forecast_backtest""",
    )[0]
    pick = fc[0][0]
    bt = q(
        conn,
        """SELECT b.month, b.actual_rate, b.linear_rate, b.ma3_rate FROM forecast_backtest b
                     JOIN district d ON d.district_id = b.district_id WHERE d.name = :n ORDER BY b.month""",
        n=pick,
    )
    hist = q(
        conn,
        """SELECT month, rate_pct FROM v_attendance_rate WHERE area_level = 'DISTRICT'
                       AND district = :n ORDER BY month""",
        n=pick,
    )
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(10.5, 4.6), gridspec_kw={"width_ratios": [1.15, 1]})
    a1.plot([h[0] for h in hist], [h[1] for h in hist], color=INK2, linewidth=2, label="actual")
    a1.plot(
        [b[0] for b in bt],
        [100 * b[2] for b in bt],
        color=BLUE,
        linewidth=2,
        linestyle="--",
        marker="o",
        markersize=4,
        label="linear trend (predicted)",
    )
    a1.plot(
        [b[0] for b in bt],
        [100 * b[3] for b in bt],
        color=ORANGE,
        linewidth=2,
        linestyle="--",
        marker="s",
        markersize=4,
        label="3-month average (predicted)",
    )
    a1.legend(frameon=False, fontsize=7.5, loc="lower left")
    a1.set_ylabel("attendance rate, %")
    a1.tick_params(axis="x", labelrotation=45)
    a1.set_title(
        f"Backtest in {pick}: each month predicted from earlier ones", loc="left", fontsize=9, color=INK2
    )
    shown = fc[:8] + fc[-4:]
    hbar(
        a2,
        [f[0] for f in shown],
        [float(f[6]) for f in shown],
        color=[WARN if f[10] == "LOW" else BLUE for f in shown],
    )
    a2.axvline(70, color=WARN, linewidth=1, linestyle=":")
    a2.set_xlabel("forecast attendance rate, %  (dotted line: 70% warning)")
    a2.set_xlim(0, 110)
    a2.set_title(f"Forecast for {fc[0][9]:%b %Y}, lowest 8 and highest 4", loc="left", fontsize=9, color=INK2)
    c6 = finish(fig, a1, "Q6  Expected attendance next month", "q6_forecast")
    flagged = [f for f in fc if f[10] == "LOW"]
    add("## Q6. Expected attendance next month, by district\n")
    add(f"![Q6]({c6})\n")
    add(
        f"Two methods were backtested walk-forward over every district: the linear trend's mean absolute "
        f"error was {mae[0]} points and the 3-month average's {mae[1]} points. The better one is used per "
        f"district (linear in {wins} of {len(fc)}). {len(flagged)} districts are forecast under 70% and got a "
        "FORECAST_LOW alert"
        + (": " + ", ".join(f"{f[0]} ({f[6]}%)" for f in flagged) if flagged else "")
        + ".\n"
    )
    add(
        "| District | Linear | 3-mo avg | Error L | Error M | Used | Forecast | People |\n"
        "|---|---:|---:|---:|---:|---|---:|---:|"
    )
    for f in fc:
        add(f"| {f[0]} | {f[1]}% | {f[2]}% | {f[3]} | {f[4]} | {f[5]} | {f[6]}% | {f[7]:,} of {f[8]:,} |")
    add("")

    # ------------------------------------------------------------- findings
    add("## Findings\n")
    add("From the real source data:\n")
    add(
        f'1. **One cell was listed twice.** Kirehe › Mahama has both "Munini" (9 villages) and "Umunini" '
        f"(1 village, Ihuriro): the same cell with the Kinyarwanda prefix *U-*. The raw file therefore has "
        f"2,149 cells; after folding the variant there are {load['cells']:,}, the official count."
    )
    add(
        f"2. **OpenStreetMap names few villages.** {load['unnamed']:,} of {load['places']:,} HOTOSM places "
        f"({100 * load['unnamed'] / load['places']:.0f}%) have no name, and {load['notfound']:,} named ones "
        f"match no village in their sector. Only {load['places_ok']:,} villages "
        f"({100 * load['places_ok'] / load['villages']:.1f}%) could be placed on a map, so a location layer "
        "needs another source.\n"
    )
    add("From the generated sessions (they show what the system reports, not real Rwandan behaviour):\n")
    add(
        f"3. **Rain costs work.** Task completion falls from {rainy.get('dry', 0)}% in dry months to "
        f"{rainy.get('rainy', 0)}% in rainy ones, and HEAVY_RAIN is among the most reported challenges."
    )
    add(
        f"4. **Long absence is common but specific.** {100 * streaks[0] / total_res:.1f}% of residents had a run "
        f"of 3+ misses and {streaks[1]:,} are still in one (longest {streaks[2]} sessions); because the system "
        "names them, leaders can follow up person by person instead of chasing a village-wide rate."
    )
    add(
        f"5. **Shortages are common.** {100 * short_tot[0] / short_tot[1]:.1f}% of material lines received less "
        "than requested, most often in " + ", ".join(s[0] for s in short[:3]) + ".\n"
    )
    (OUT / "answers.md").write_text("\n".join(md))
    print(f"wrote {OUT / 'answers.md'} and {len(list(CHARTS.glob('*.png')))} charts")


if __name__ == "__main__":
    main()
