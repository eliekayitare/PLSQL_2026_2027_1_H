
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- Drop old versions so the script can be run again
DECLARE
  TYPE t_names IS TABLE OF VARCHAR2(30);
  l_tables t_names := t_names('STG_MATCHSTATS', 'STG_MATCHES', 'STG_PLAYERS', 'STG_SETS', 'STG_TEAMS');
BEGIN
  FOR i IN 1 .. l_tables.COUNT LOOP
    BEGIN
      EXECUTE IMMEDIATE 'DROP TABLE ' || l_tables(i) || ' PURGE';
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE <> -942 THEN RAISE; END IF;
    END;
  END LOOP;
END;
/

-- ---------------------------------------------------------------------
-- matchstats.csv: one row per player per match (32,755 rows)
-- ---------------------------------------------------------------------
CREATE TABLE stg_matchstats (
  league_gender VARCHAR2(20),  season_id   VARCHAR2(20),  match_id    VARCHAR2(20),
  team_id       VARCHAR2(20),  player_id   VARCHAR2(20),  shirt_number VARCHAR2(20),
  vote          VARCHAR2(20),  pt_tot      VARCHAR2(20),  pt_bp       VARCHAR2(20),
  pt_profloss   VARCHAR2(20),  serv_tot    VARCHAR2(20),  serv_err    VARCHAR2(20),
  serv_pt       VARCHAR2(20),  rec_tot     VARCHAR2(20),  rec_err     VARCHAR2(20),
  rec_pos       VARCHAR2(20),  rec_per     VARCHAR2(20),  att_tot     VARCHAR2(20),
  att_err       VARCHAR2(20),  att_blo     VARCHAR2(20),  att_pt      VARCHAR2(20),
  att_per       VARCHAR2(20),  blo_pt      VARCHAR2(20)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY courtedge_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY DETECTED NEWLINE    -- works with Windows (CRLF) and Unix (LF) line endings
    CHARACTERSET AL32UTF8                    -- keeps umlauts like ü in names
    SKIP 1                                   -- skip the header row
    BADFILE courtedge_dir:'stg_matchstats.bad'
    LOGFILE courtedge_dir:'stg_matchstats.log'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('matchstats.csv')
)
REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- matches.csv: one row per team per match, 2 rows per match (3,392 rows)
-- CSV column "match" (home/away) is called home_away here: MATCH is awkward as a column name
-- ---------------------------------------------------------------------
CREATE TABLE stg_matches (
  league_gender     VARCHAR2(20),  season_id   VARCHAR2(20),  competition_stage VARCHAR2(40),
  match_id          VARCHAR2(20),  home_away   VARCHAR2(10),  match_day         VARCHAR2(20),
  date_time         VARCHAR2(30),  spectators  VARCHAR2(20),  match_duration    VARCHAR2(20),
  team_id           VARCHAR2(20),  team_name   VARCHAR2(200), set_won           VARCHAR2(20)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY courtedge_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY DETECTED NEWLINE
    CHARACTERSET AL32UTF8
    SKIP 1
    BADFILE courtedge_dir:'stg_matches.bad'
    LOGFILE courtedge_dir:'stg_matches.log'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('matches.csv')
)
REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- players.csv: one row per player per team per season (1,853 rows)
-- ---------------------------------------------------------------------
CREATE TABLE stg_players (
  season_id     VARCHAR2(20),  league_gender VARCHAR2(20),  team_id      VARCHAR2(20),
  team_name     VARCHAR2(200), lastname      VARCHAR2(100), firstname    VARCHAR2(100),
  height        VARCHAR2(20),  gender        VARCHAR2(20),  birthdate    VARCHAR2(30),
  shirt_number  VARCHAR2(20),  position      VARCHAR2(40),  nationality  VARCHAR2(60),
  player_id     VARCHAR2(20)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY courtedge_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY DETECTED NEWLINE
    CHARACTERSET AL32UTF8
    SKIP 1
    BADFILE courtedge_dir:'stg_players.bad'
    LOGFILE courtedge_dir:'stg_players.log'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('players.csv')
)
REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- sets.csv: one row per team per set (12,660 rows)
-- CSV columns "match" and "set" are called home_away and set_no here (SET is a reserved word)
-- ---------------------------------------------------------------------
CREATE TABLE stg_sets (
  league_gender VARCHAR2(20),  season_id   VARCHAR2(20),  match_id     VARCHAR2(20),
  home_away     VARCHAR2(10),  team_id     VARCHAR2(20),  team_name    VARCHAR2(200),
  set_no        VARCHAR2(20),  set_duration VARCHAR2(20), pt_set       VARCHAR2(20)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY courtedge_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY DETECTED NEWLINE
    CHARACTERSET AL32UTF8
    SKIP 1
    BADFILE courtedge_dir:'stg_sets.bad'
    LOGFILE courtedge_dir:'stg_sets.log'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('sets.csv')
)
REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- teams.csv: team venue per season (137 rows)
-- ---------------------------------------------------------------------
CREATE TABLE stg_teams (
  season_id      VARCHAR2(20),  league_gender VARCHAR2(20),  team_id     VARCHAR2(20),
  team_name      VARCHAR2(200), gym_address   VARCHAR2(200), max_spectators VARCHAR2(20),
  lon            VARCHAR2(30),  lat           VARCHAR2(30)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY courtedge_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY DETECTED NEWLINE
    CHARACTERSET AL32UTF8
    SKIP 1
    BADFILE courtedge_dir:'stg_teams.bad'
    LOGFILE courtedge_dir:'stg_teams.log'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('teams.csv')
)
REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- Check: Oracle can read every file and the row counts match the CSVs
-- Expected: 32755, 3392, 1853, 12660, 137
-- ---------------------------------------------------------------------
SELECT 'STG_MATCHSTATS' AS staging_table, COUNT(*) AS rows_read, 32755 AS expected FROM stg_matchstats
UNION ALL SELECT 'STG_MATCHES', COUNT(*), 3392  FROM stg_matches
UNION ALL SELECT 'STG_PLAYERS', COUNT(*), 1853  FROM stg_players
UNION ALL SELECT 'STG_SETS',    COUNT(*), 12660 FROM stg_sets
UNION ALL SELECT 'STG_TEAMS',   COUNT(*), 137   FROM stg_teams;

-- A quick look at the first rows (umlauts such as "Bühl" must display correctly)
SELECT * FROM stg_matchstats FETCH FIRST 3 ROWS ONLY;
SELECT team_id, team_name FROM stg_matches WHERE team_name LIKE '%hl%' FETCH FIRST 3 ROWS ONLY;