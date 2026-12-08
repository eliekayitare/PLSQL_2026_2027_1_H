# CourtEdge – Source Data Dictionary

Source: volleystat (github.com/bozhinvi/volleystat), CC0 licence. German Volleyball Bundesliga,
first division, men and women, seasons 2013/14 to 2018/19. The R `.rda` files were converted to CSV
without changing any value. All cleaning is done in Oracle PL/SQL.

Profiled on 8 Dec 2026.

## matchstats.csv – one row per player per match (main table)

32,755 rows × 23 columns.

| Column | Meaning | Type in file | Notes from profiling |
|---|---|---|---|
| league_gender | Men or Women | text | 2 values |
| season_id | Season code, 1314 = 2013/14 | integer | 6 seasons |
| match_id | Match ID | integer | Unique only together with season_id |
| team_id | Team ID | integer | Same team keeps its ID across seasons |
| player_id | Player ID | decimal (e.g. 2.0) | **Unique only within a team and season** |
| shirt_number | Shirt number | integer | |
| vote | Player rating given after the match | text | Empty in 12,764 rows (39%) |
| pt_tot | Total points scored | decimal | |
| pt_bp | Break points (points won on own serve) | decimal | |
| pt_profloss | Points won minus points lost | decimal | **Negative in 8,705 rows – valid** (range −17 to 31) |
| serv_tot | Serves | decimal | |
| serv_err | Serve errors | decimal | Never above serv_tot |
| serv_pt | Aces (serve points) | decimal | |
| rec_tot | Receptions | decimal | |
| rec_err | Reception errors | decimal | Never above rec_tot |
| rec_pos | Positive receptions, % | decimal | 0–100 |
| rec_per | Perfect receptions, % | decimal | 0–100 |
| att_tot | Attacks | decimal | |
| att_err | Attack errors | decimal | |
| att_blo | Attacks blocked by the opponent | decimal | |
| att_pt | Attack points (kills) | decimal | err + blo + pt never above att_tot |
| att_per | Attack points as % of attacks | decimal | Matches att_pt / att_tot × 100 |
| blo_pt | Block points | decimal | |

Problems found: 4 exact duplicate rows; 268 rows (56 players) whose player is not in players.csv;
4 rows with every statistic at zero.

## matches.csv – one row per team per match (2 rows per match)

3,392 rows × 12 columns (1,696 matches).

| Column | Meaning | Notes |
|---|---|---|
| league_gender | Men or Women | |
| season_id | Season code | |
| competition_stage | Main round, Pre-Playoff, Quarterfinal, Semifinal, Finale, Playdown | |
| match_id | Match ID | |
| match | home or away | |
| match_day | Round number | Empty for all 524 playoff rows (playoffs have no round) |
| date_time | Start date and time | 2013-10-15 to 2019-05-12, never empty |
| spectators | Spectators | 2 matches with 0 |
| match_duration | Minutes | Empty in 18 rows |
| team_id | Team ID | |
| team_name | Team name that season | 9 team IDs have more than one name (sponsor changes) |
| set_won | Sets won by this team | Always 3–0, 3–1 or 3–2 per match |

## players.csv – one row per player per team per season

1,853 rows × 13 columns (about 940 different people, matched on name + birth date).

| Column | Meaning | Notes |
|---|---|---|
| season_id, league_gender, team_id, team_name | Team-season | Some spellings differ from matches.csv (Buehl vs Bühl) |
| lastname, firstname | Name | |
| height | Height in cm | One value of 78 cm (typo); otherwise 158–212 |
| gender | male / female | Always matches the league |
| birthdate | YYYY-MM-DD | All valid |
| shirt_number | Shirt number | Empty in 2 rows |
| position | Setter, Outside spiker, Middle block, Diagonal, Libero, Universal | |
| nationality | Country | |
| player_id | Player ID within the team-season | Empty in 2 rows (SSC Schwerin) |

## sets.csv – one row per team per set

12,660 rows × 9 columns.

| Column | Meaning | Notes |
|---|---|---|
| league_gender, season_id, match_id, match, team_id, team_name | Match and team | |
| set | Set number | 1–5 |
| set_duration | Minutes | 0 in 6 rows, empty in 66 |
| pt_set | Points won in the set | 3–43 |

## teams.csv – team venues per season

137 rows × 8 columns: season_id, league_gender, team_id, team_name, gym_adress, max_spectators
(empty in 1 row), lon, lat.
