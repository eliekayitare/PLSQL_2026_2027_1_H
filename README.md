# CourtEdge

**An intelligent volleyball player performance, talent identification and team strategy management system**
INSY8311 – Database Development with PL/SQL · Final project
Student: 20252SEN187 – Enock Kwihangana

## 1. Problem and users

Volleyball coaches, scouts and team managers compare players and teams using scattered match sheets.
CourtEdge centralises validated match statistics in Oracle, enforces business rules in PL/SQL,
runs a scouting workflow and gives evidence-based player and team analytics.

| Role | Can do |
|---|---|
| Administrator | Manage users, roles and account status; run the data load; view audit history |
| Coach | View team analytics; record evaluations for the teams assigned to them |
| Scout | Search and compare players; submit scouting reports |
| Team Manager / Analyst | Record match statistics; review scouting reports; view forecasts and reports |

## 2. Data

Source: [volleystat](https://github.com/bozhinvi/volleystat) (German Volleyball Bundesliga, CC0 licence).

| File | Rows | Columns |
|---|---|---|
| matchstats.csv | 32,755 | 23 |
| matches.csv | 3,392 | 12 |
| players.csv | 1,853 | 13 |
| sets.csv | 12,660 | 9 |
| teams.csv | 137 | 8 |

Seasons 2013/14 – 2018/19, men's and women's first division. See `docs/data_dictionary.md`.

## 3. How to run

1. As SYS, connected to the pluggable database (XEPDB1 or FREEPDB1): run `database/00_users_and_grants.sql`.
2. Copy `data/raw/*.csv` to `C:\courtedge\data`.
3. As COURTEDGE: run `database/run_all.sql`.
4. Run the notebooks in `notebooks/` in number order.

*(Sections for design, cleaning, rules, triggers, charts, findings, prediction, AI and the interface are added as the project is built.)*

## 4. Repository layout

```
database/     SQL scripts in run order, packages, tests
data/raw/     Original CSV files (unchanged)
notebooks/    Data conversion, charts and findings, prediction, Ask CourtEdge AI
docs/         ERD, data dictionary, cleaning decisions, report, screenshots
```
