"""
Download daily rainfall (precipitation_sum) for 30 Rwandan districts from the
Open-Meteo Historical Weather API (free, public, no key needed).
Output: rainfall_raw.csv  ->  district_name,obs_date,precipitation
Standard library only. Run:  python download_rainfall.py
Expected: 30 districts x 3653 days = 109,590 data rows (2016-01-01..2025-12-31)
Coordinates are approximate district centres; Open-Meteo snaps to its own grid.
"""
import csv
import json
import time
import urllib.error
import urllib.parse
import urllib.request

START, END = "2016-01-01", "2025-12-31"
API = "https://archive-api.open-meteo.com/v1/archive"

# Must match the names in 02_districts.sql exactly
DISTRICTS = [
    ("Gasabo", -1.89, 30.12), ("Kicukiro", -1.98, 30.10), ("Nyarugenge", -1.96, 30.05),
    ("Nyanza", -2.35, 29.75), ("Gisagara", -2.60, 29.85), ("Nyaruguru", -2.70, 29.55),
    ("Huye", -2.60, 29.74), ("Nyamagabe", -2.47, 29.41), ("Ruhango", -2.23, 29.78),
    ("Muhanga", -2.08, 29.75), ("Kamonyi", -2.00, 29.90),
    ("Karongi", -2.17, 29.35), ("Rutsiro", -1.95, 29.33), ("Rubavu", -1.68, 29.35),
    ("Nyabihu", -1.65, 29.50), ("Ngororero", -1.87, 29.62), ("Rusizi", -2.48, 28.90),
    ("Nyamasheke", -2.35, 29.10),
    ("Rulindo", -1.75, 29.98), ("Gakenke", -1.69, 29.78), ("Musanze", -1.50, 29.63),
    ("Burera", -1.47, 29.83), ("Gicumbi", -1.58, 30.07),
    ("Rwamagana", -1.95, 30.43), ("Nyagatare", -1.30, 30.33), ("Gatsibo", -1.58, 30.40),
    ("Kayonza", -1.88, 30.65), ("Kirehe", -2.27, 30.70), ("Ngoma", -2.15, 30.50),
    ("Bugesera", -2.20, 30.15),
]


def fetch(lat, lon, retries=5):
    params = urllib.parse.urlencode({
        "latitude": lat, "longitude": lon,
        "start_date": START, "end_date": END,
        "daily": "precipitation_sum", "timezone": "Africa/Kigali",
    })
    url = f"{API}?{params}"
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(url, timeout=60) as r:
                return json.load(r)["daily"]
        except urllib.error.HTTPError as e:
            wait = 30 * (attempt + 1) if e.code == 429 else 5 * (attempt + 1)
            print(f"  HTTP {e.code}, retrying in {wait}s")
            time.sleep(wait)
        except Exception as e:  # network hiccup
            print(f"  error {e}, retrying")
            time.sleep(5 * (attempt + 1))
    raise RuntimeError(f"Failed for {lat},{lon}")


def main():
    total = 0
    with open("rainfall_raw.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["district_name", "obs_date", "precipitation"])
        for name, lat, lon in DISTRICTS:
            d = fetch(lat, lon)
            for day, mm in zip(d["time"], d["precipitation_sum"]):
                w.writerow([name, day, "" if mm is None else mm])
            total += len(d["time"])
            print(f"{name}: {len(d['time'])} rows")
            time.sleep(2)  # be polite to the free API
    print(f"Done. {total} rows written to rainfall_raw.csv")


if __name__ == "__main__":
    main()
