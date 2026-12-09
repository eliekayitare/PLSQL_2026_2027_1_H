# CourtEdge – Data Cleaning Decisions

The 5 CSV files are never edited. Oracle reads them through external tables (`STG_*`, every column as text),
and the package `PKG_ETL` checks every row in PL/SQL. Each source row is either **loaded** or kept in
`LOAD_REJECTS` with a **reason**, so for every file: rows read = rows loaded + rows rejected.
Rows that are loaded after a correction are also logged, with outcome **FIXED**.

## Load result (load run 1, 9 Dec 2026, 28 seconds)

| File | Read | Loaded | Rejected | Fixed | Result |
|---|---|---|---|---|---|
| teams.csv | 137 | 137 | 0 | 9 | 32 teams, 137 team seasons |
| players.csv | 1,853 | 1,851 | 2 | 1 | 938 people, 1,851 player seasons |
| matches.csv | 3,392 | 3,392 | 0 | 0 | 1,696 matches (2 CSV rows per match) |
| sets.csv | 12,660 | 12,660 | 0 | 72 | 12,660 sets |
| matchstats.csv | 32,755 | 32,483 | 272 | 0 | 32,483 player match statistics |
| **Total** | **50,797** | **50,523** | **274** | **82** | |

Run it with `EXEC pkg_etl.run_load(p_user_id => 1);` and see the report again with `EXEC pkg_etl.print_report;`.

## Decisions

| # | Problem found in the data | Rows | Decision | Why | Reason code |
|---|---|---|---|---|---|
| 1 | The same player, match and team appear twice in matchstats | 4 | **Reject** the second copy, keep the first | Counting a performance twice would inflate every total and average | `DUPLICATE_ROW` |
| 2 | Statistics for a player who is not in players.csv | 268 (56 players) | **Reject** | The statistics cannot be linked to a person, team or position; a guess would create a fake player | `UNKNOWN_PLAYER` |
| 3 | Player rows with no `player_id` (SSC Schwerin) | 2 | **Reject** | Without the id no statistics row can ever point to them | `MISSING_PLAYER_ID` |
| 4 | Height of 78 cm for a setter | 1 | **Fix**: height stored as NULL, player kept | Clearly a typing error (probably 178); the player and their statistics are still valid. Valid range 150–230 cm. | `HEIGHT_OUT_OF_RANGE` |
| 5 | The same club under different names (sponsor changes, e.g. Solingen Volleys → Bergische Volleys) | 9 clubs | **Fix**: one `TEAMS` row per club id, the name stored per season in `TEAM_SEASONS` | Treating each name as a new team would break season-to-season comparisons | `TEAM_NAME_VARIANT` |
| 6 | Set duration missing | 66 sets | **Fix**: duration NULL, set kept | The set's points are still correct and needed for results | `MISSING_DURATION` |
| 7 | Set duration of 0 minutes | 6 sets | **Fix**: duration NULL, set kept | A set cannot last 0 minutes; the points are still valid | `INVALID_DURATION` |
| 8 | `pt_profloss` is negative in 8,705 rows | 8,705 | **Keep** | It means points won minus points lost, so negative values are correct. A blanket "no negatives" rule would have destroyed a quarter of the data. | – |
| 9 | `vote` (player rating) empty in 12,764 rows (39%) | 12,764 | **Keep** as NULL | Not every player receives a rating; NULL means "no rating", not 0 | – |
| 10 | `match_day` empty for playoff matches | 524 rows | **Keep** as NULL | Playoff matches have no round number | – |
| 11 | Spelling differs between files ("Buehl" in players.csv, "Bühl" in matches.csv) | – | **Avoided**: teams are matched on their id, never on their name | Name matching would split one club into two | – |
| 12 | Source `player_id` is only unique within one team and one season | all | **Design**: surrogate keys; `PLAYERS` holds each person once (matched on name + birth date), `PLAYER_SEASONS` keeps the source id | Using the source id as a key would merge different people | – |
| 13 | Rows where every statistic is 0 | 4 | **Keep** | The player was on the match sheet but had no recorded actions; analytics use minimum-attempt thresholds | – |

## Checks that found no problems (they still run)

These rules found no bad rows in the historical data, but `PKG_ETL` still checks them because new
statistics entered later must obey them (they are also business rule R3 and CHECK constraints):

- every number converts correctly (`BAD_NUMBER`)
- no negative counts (`NEGATIVE_COUNT`)
- serve errors + aces ≤ serves (`SERVE_SUM_GT_TOTAL`)
- reception errors ≤ receptions (`RECEPTION_ERR_GT_TOTAL`)
- attack errors + blocked + kills ≤ attacks (`ATTACK_SUM_GT_TOTAL`)
- the player's team actually played in that match (`TEAM_NOT_IN_MATCH`)
- every match has exactly one home and one away row (`INCOMPLETE_MATCH`)
- every date is valid (`BAD_DATE`)

## How it works (PL/SQL features used)

- **External tables** read the CSV files directly from the Oracle directory `COURTEDGE_DIR`.
- **Explicit cursors** read the staging tables. The cursor's SQL *flags* each row (`ROW_NUMBER()` marks
  duplicates, `LEFT JOIN`s show which links are missing); PL/SQL then *decides* what to do with it.
- **BULK COLLECT ... LIMIT 1000** fetches 1,000 rows at a time instead of one by one.
- **FORALL ... SAVE EXCEPTIONS** inserts each batch of good rows in one call. If the database still refuses a
  row (a constraint), the custom exception `e_bulk_errors` (ORA-24381) catches it and every failed row is
  logged from `SQL%BULK_EXCEPTIONS`; the other rows are still saved.
- If anything unexpected fails, the whole load is rolled back and the run is marked `FAILED` in `LOAD_RUNS`,
  so no half-loaded data is left behind.
- Only an active user whose role has the `RUN_LOAD` permission can start a load
  (inactive user: ORA-20001; wrong role: ORA-20002).