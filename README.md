# Global Earthquake Monitoring and Risk Alert System

INSY 8311 final project. Andy Nkurunziza, student ID 29815.

An Oracle PL/SQL system that stores worldwide earthquake records, answers questions about them,
raises alerts for strong events and forecasts the monthly number of earthquakes.
It does not predict when or where an earthquake will happen.

## Data

USGS ComCat, magnitude 5.0 and above, 2010 to 2025.

- [2010 to 2017](https://earthquake.usgs.gov/fdsnws/event/1/query?format=csv&starttime=2010-01-01&endtime=2018-01-01&minmagnitude=5&orderby=time-asc), saved as `quakes_2010_2017.csv`
- [2018 to 2025](https://earthquake.usgs.gov/fdsnws/event/1/query?format=csv&starttime=2018-01-01&endtime=2026-01-01&minmagnitude=5&orderby=time-asc), saved as `quakes_2018_2025.csv`

29,289 rows read, 29,229 loaded, 60 rejected (not earthquakes).

## Setup (Oracle 21c XE, service XEPDB1)

1. Put the two CSV files in `C:\quake_data`.
2. As an administrator, run (choose your own password):

```sql
CREATE USER quake IDENTIFIED BY your_password;
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER TO quake;
ALTER USER quake QUOTA UNLIMITED ON users;
CREATE OR REPLACE DIRECTORY quake_dir AS 'C:\quake_data';
GRANT READ, WRITE ON DIRECTORY quake_dir TO quake;
```

3. As `quake`, run the files in `sql/` in order: 01, 02, 03, 04.

## Using the system

Demo users: `ADMIN1`, `OFFICER1`, `PUBLIC1`.

```sql
SET SERVEROUTPUT ON
BEGIN
    pkg_reports.search_events('PUBLIC1', 'Japan', 6, DATE '2024-01-01', DATE '2025-12-31');
    pkg_alerts.show_published('PUBLIC1');
    pkg_forecast.run_forecast('OFFICER1');
    pkg_reports.show_history('ADMIN1');
END;
/
```

## Screenshots

### Data load
![Data load](screenshots/load.PNG)

### Rules blocking actions
![Rules](screenshots/rules.PNG)

### Questions and charts
![Charts](screenshots/charts.PNG)

### Forecast
![Forecast](screenshots/forecast.PNG)
