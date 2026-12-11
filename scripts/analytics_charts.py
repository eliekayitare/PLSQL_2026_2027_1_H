"""Phase 5 charts: reads the analytics results from Oracle (CROPINS) and saves 3 PNG charts.
Run:  pip install oracledb matplotlib   then   python analytics_charts.py
Charts are written to the current folder.  Data: Open-Meteo rainfall (real); farmers/policies/claims (simulated)."""
import getpass
import oracledb
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

pw = getpass.getpass("CROPINS password: ")
conn = oracledb.connect(user="cropins", password=pw, dsn="localhost:1521/XEPDB1")
cur = conn.cursor()

# Chart 1: payout per year (finding 1)
cur.execute("""SELECT EXTRACT(YEAR FROM s.end_date) yr, SUM(c.payout_amount)
               FROM claim c JOIN policy p ON p.policy_id = c.policy_id
               JOIN season s ON s.season_id = p.season_id
               GROUP BY EXTRACT(YEAR FROM s.end_date) ORDER BY 1""")
rows = {int(y): float(v) for y, v in cur.fetchall()}
years = list(range(2016, 2026))
vals = [rows.get(y, 0) / 1e6 for y in years]
plt.figure(figsize=(8, 4.5))
plt.bar([str(y) for y in years], vals, color="#2a6f97")
plt.title("Simulated payouts per year (RWF millions)")
plt.xlabel("Year (season end)")
plt.ylabel("Payout, millions RWF")
plt.tight_layout()
plt.savefig("chart1_payout_per_year.png", dpi=150)
plt.close()

# Chart 2: payout under different caps (finding 3)
cur.execute("""SELECT cap_pct,
                      SUM(calc_payout(sum_insured, trigger_mm, exit_mm, season_rainfall_mm, cap_pct))
               FROM v_policy_season_rainfall
               CROSS JOIN (SELECT 40 AS cap_pct FROM dual UNION ALL SELECT 60 FROM dual
                           UNION ALL SELECT 80 FROM dual UNION ALL SELECT 100 FROM dual)
               GROUP BY cap_pct ORDER BY cap_pct""")
caps = cur.fetchall()
plt.figure(figsize=(6, 4.5))
plt.bar([f"{int(c)}%" for c, _ in caps], [float(v) / 1e6 for _, v in caps], color="#e07a1f")
plt.title("Total simulated payout by payout cap")
plt.xlabel("Payout cap (% of sum insured)")
plt.ylabel("Total payout, millions RWF")
plt.tight_layout()
plt.savefig("chart2_payout_by_cap.png", dpi=150)
plt.close()

# Chart 3: ten riskiest district-seasons (finding 2)
cur.execute("""SELECT district_name || ' ' || season_code, var_pct FROM (
                 SELECT d.district_name, s.season_code,
                        STDDEV(t.total) / AVG(t.total) * 100 AS var_pct
                   FROM (SELECT r.district_id, s.season_id, SUM(r.rain_mm) AS total
                           FROM season s JOIN rainfall_daily r ON r.obs_date BETWEEN s.start_date AND s.end_date
                          WHERE s.season_year <= 2025 GROUP BY r.district_id, s.season_id) t
                   JOIN season s ON s.season_id = t.season_id
                   JOIN district_location d ON d.district_id = t.district_id
                  GROUP BY d.district_name, s.season_code ORDER BY var_pct DESC)
               FETCH FIRST 10 ROWS ONLY""")
r = cur.fetchall()[::-1]
plt.figure(figsize=(7, 4.5))
plt.barh([a for a, _ in r], [float(b) for _, b in r], color="#6a994e")
plt.title("Riskiest district-seasons (rainfall variability, %)")
plt.xlabel("Standard deviation / average of season rainfall (%)")
plt.tight_layout()
plt.savefig("chart3_riskiest_districts.png", dpi=150)
plt.close()

conn.close()
print("Saved chart1_payout_per_year.png, chart2_payout_by_cap.png, chart3_riskiest_districts.png")
