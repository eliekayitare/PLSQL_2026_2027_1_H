-- =====================================================================
-- CourtEdge - PKG_ETL body
-- Run as COURTEDGE (F5), after pkg_etl.pks.
--
-- Load order (parents before children):
--   1 teams + team_seasons   (from STG_TEAMS and STG_MATCHES)
--   2 players + player_seasons (STG_PLAYERS)
--   3 matches                 (STG_MATCHES, 2 rows per match -> 1 row)
--   4 match_sets              (STG_SETS)
--   5 player_match_stats      (STG_MATCHSTATS, BULK COLLECT + FORALL)
--   6 player_season_summary   (totals rebuilt once)
--
-- Every source row is either loaded or written to LOAD_REJECTS with a
-- reason, so for each file: rows read = rows loaded + rows rejected.
-- Rows that are loaded after a correction are also logged, as FIXED.
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_etl AS

  g_run_id    NUMBER;          -- current LOAD_RUNS row
  g_user_id   NUMBER;          -- CourtEdge user running the load
  g_step_rej  PLS_INTEGER;     -- rejected rows in the current step
  g_step_fix  PLS_INTEGER;     -- fixed rows in the current step
  g_tot_read  PLS_INTEGER;
  g_tot_rej   PLS_INTEGER;
  g_tot_fix   PLS_INTEGER;

  c_batch CONSTANT PLS_INTEGER := 1000;   -- rows per BULK COLLECT fetch

  -- -------------------------------------------------------------------
  -- Small helpers
  -- -------------------------------------------------------------------
  FUNCTION to_num(p_text IN VARCHAR2) RETURN NUMBER IS
    PRAGMA UDF;   -- makes calls from SQL faster
  BEGIN
    RETURN TO_NUMBER(TRIM(p_text) DEFAULT NULL ON CONVERSION ERROR,
                     '999999999990D9999999999', 'NLS_NUMERIC_CHARACTERS=''.,''');
  END to_num;

  -- Reads 'YYYY-MM-DD' or 'YYYY-MM-DD HH24:MI:SS'; NULL if the text is not a valid date
  FUNCTION to_dt(p_text IN VARCHAR2) RETURN DATE IS
  BEGIN
    IF LENGTH(TRIM(p_text)) > 10 THEN
      RETURN TO_DATE(TRIM(p_text) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS');
    END IF;
    RETURN TO_DATE(TRIM(p_text) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD');
  END to_dt;

  PROCEDURE say(p_text IN VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_text);
  END say;

  -- Keeps a bad (or corrected) source row with its reason
  PROCEDURE log_reject(p_table   IN VARCHAR2,
                       p_row_no  IN NUMBER,
                       p_raw     IN VARCHAR2,
                       p_reason  IN VARCHAR2,
                       p_outcome IN VARCHAR2 DEFAULT 'REJECTED',
                       p_detail  IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    INSERT INTO load_rejects (load_run_id, source_table, source_row_no, raw_data,
                              reason_code, outcome, detail)
    VALUES (g_run_id, p_table, p_row_no, SUBSTR(p_raw, 1, 4000),
            p_reason, p_outcome, SUBSTR(p_detail, 1, 400));
    IF p_outcome = 'FIXED' THEN
      g_step_fix := g_step_fix + 1;
    ELSE
      g_step_rej := g_step_rej + 1;
    END IF;
  END log_reject;

  PROCEDURE start_step IS
  BEGIN
    g_step_rej := 0;
    g_step_fix := 0;
  END start_step;

  -- One line of the load report per source file
  PROCEDURE end_step(p_file IN VARCHAR2, p_read IN PLS_INTEGER, p_result IN VARCHAR2) IS
  BEGIN
    g_tot_read := g_tot_read + p_read;
    g_tot_rej  := g_tot_rej  + g_step_rej;
    g_tot_fix  := g_tot_fix  + g_step_fix;
    say(RPAD(p_file, 15) ||
        ' read '     || LPAD(p_read, 6) ||
        '  loaded '  || LPAD(p_read - g_step_rej, 6) ||
        '  rejected '|| LPAD(g_step_rej, 4) ||
        '  fixed '   || LPAD(g_step_fix, 3) ||
        '  -> '      || p_result);
  END end_step;

  -- Only an active user whose role has RUN_LOAD may load data.
  -- (Day 2: this becomes a call to pkg_security.check_access.)
  PROCEDURE check_permission(p_user_id IN NUMBER) IS
    l_status app_users.status%TYPE;
    l_role   roles.role_code%TYPE;
    l_count  PLS_INTEGER;
  BEGIN
    BEGIN
      SELECT u.status, r.role_code
      INTO   l_status, l_role
      FROM   app_users u JOIN roles r ON r.role_id = u.role_id
      WHERE  u.user_id = p_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20004, 'Unknown user id ' || p_user_id || '.');
    END;

    IF l_status <> 'ACTIVE' THEN
      RAISE_APPLICATION_ERROR(-20001,
        'Your account is ' || LOWER(l_status) || '. Contact the administrator.');
    END IF;

    SELECT COUNT(*) INTO l_count
    FROM   role_permissions p JOIN roles r ON r.role_id = p.role_id
    WHERE  r.role_code = l_role AND p.action_code = 'RUN_LOAD';

    IF l_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20002, 'Role ' || l_role || ' cannot RUN_LOAD.');
    END IF;
  END check_permission;

  -- Removes previously loaded data (children first) so the load can run again
  PROCEDURE reset_data IS
  BEGIN
    DELETE FROM player_season_summary;
    DELETE FROM performance_alerts;
    DELETE FROM predictions;
    DELETE FROM scouting_reports;
    DELETE FROM team_evaluations;
    DELETE FROM coach_teams;
    DELETE FROM player_match_stats;
    DELETE FROM match_sets;
    DELETE FROM matches;
    DELETE FROM player_seasons;
    DELETE FROM players;
    DELETE FROM team_seasons;
    DELETE FROM teams;
    say('Previous data removed (p_reset => TRUE).');
  END reset_data;

  -- -------------------------------------------------------------------
  -- 1. Teams and team seasons
  --    Problem handled: the same team_id has different (sponsor) names in
  --    different seasons. Fix: one TEAMS row per id, name stored per season.
  -- -------------------------------------------------------------------
  PROCEDURE load_teams IS
    l_read  PLS_INTEGER;
    l_teams PLS_INTEGER;
    l_ts    PLS_INTEGER;
  BEGIN
    start_step;
    SELECT COUNT(*) INTO l_read FROM stg_teams;

    -- One row per club; address and coordinates from its latest season
    INSERT INTO teams (source_team_id, home_city, latitude, longitude, max_spectators)
    SELECT team_src, city, lat, lon, max_sp
    FROM (
      SELECT pkg_etl.to_num(m.team_id) AS team_src,
             REGEXP_REPLACE(t.gym_address, '^[0-9]+ *', '') AS city,   -- "42719 Solingen" -> "Solingen"
             pkg_etl.to_num(t.lat)            AS lat,
             pkg_etl.to_num(t.lon)            AS lon,
             pkg_etl.to_num(t.max_spectators) AS max_sp,
             ROW_NUMBER() OVER (PARTITION BY m.team_id
                                ORDER BY pkg_etl.to_num(t.season_id) DESC NULLS LAST) AS rn
      FROM   (SELECT DISTINCT team_id FROM stg_matches) m
      LEFT JOIN stg_teams t ON t.team_id = m.team_id
    )
    WHERE rn = 1;
    l_teams := SQL%ROWCOUNT;

    -- Team name per season, taken from the matches file
    INSERT INTO team_seasons (team_id, season_id, competition_id, team_name)
    SELECT t.team_id, se.season_id, c.competition_id, x.team_name
    FROM  (SELECT season_id, team_id, league_gender, MAX(team_name) AS team_name
           FROM   stg_matches
           GROUP  BY season_id, team_id, league_gender) x
    JOIN  teams t        ON t.source_team_id = pkg_etl.to_num(x.team_id)
    JOIN  seasons se     ON se.source_season = pkg_etl.to_num(x.season_id)
    JOIN  competitions c ON c.gender_code = DECODE(x.league_gender, 'Men', 'M', 'Women', 'W');
    l_ts := SQL%ROWCOUNT;

    -- Log each club that appears under more than one name (FIXED)
    INSERT INTO load_rejects (load_run_id, source_table, raw_data, reason_code, outcome, detail)
    SELECT g_run_id, 'TEAMS', 'team_id=' || team_id, 'TEAM_NAME_VARIANT', 'FIXED',
           SUBSTR('Kept as one team; names per season: ' ||
                  LISTAGG(DISTINCT team_name, ' | ') WITHIN GROUP (ORDER BY team_name), 1, 400)
    FROM   stg_matches
    GROUP  BY team_id
    HAVING COUNT(DISTINCT team_name) > 1;
    g_step_fix := g_step_fix + SQL%ROWCOUNT;

    end_step('TEAMS', l_read, l_teams || ' teams, ' || l_ts || ' team seasons');
  END load_teams;

  -- -------------------------------------------------------------------
  -- 2. Players and player seasons
  --    Problems handled: missing player_id (rejected), impossible height
  --    (fixed to NULL), the same person in several seasons (one PLAYERS row,
  --    matched on first name + last name + birth date).
  -- -------------------------------------------------------------------
  PROCEDURE load_players IS
    CURSOR c_players IS
      SELECT p.*, ROWNUM AS src_row FROM stg_players p;

    TYPE t_rows IS TABLE OF c_players%ROWTYPE;
    l_rows      t_rows;
    l_read      PLS_INTEGER := 0;
    l_new_ppl   PLS_INTEGER := 0;
    l_ps        PLS_INTEGER := 0;
    l_raw       VARCHAR2(4000);
    l_ts_id     team_seasons.team_season_id%TYPE;
    l_player_id players.player_id%TYPE;
    l_pos_id    positions.position_id%TYPE;
    l_height    NUMBER;
    l_birth     DATE;
    l_gender    CHAR(1);
  BEGIN
    start_step;
    OPEN c_players;
    LOOP
      FETCH c_players BULK COLLECT INTO l_rows LIMIT c_batch;
      EXIT WHEN l_rows.COUNT = 0;

      FOR i IN 1 .. l_rows.COUNT LOOP
        l_read := l_read + 1;
        l_raw  := l_rows(i).season_id || ',' || l_rows(i).team_id || ',' || l_rows(i).player_id || ',' ||
                  l_rows(i).firstname || ' ' || l_rows(i).lastname || ',' || l_rows(i).birthdate || ',' ||
                  l_rows(i).height || ',' || l_rows(i).position;

        -- Reject: no source player id, so match statistics can never be linked
        IF pkg_etl.to_num(l_rows(i).player_id) IS NULL THEN
          log_reject('PLAYERS', l_rows(i).src_row, l_raw, 'MISSING_PLAYER_ID');
          CONTINUE;
        END IF;

        -- Reject: team-season not found
        BEGIN
          SELECT ts.team_season_id INTO l_ts_id
          FROM   team_seasons ts
          JOIN   teams t    ON t.team_id    = ts.team_id
          JOIN   seasons se ON se.season_id = ts.season_id
          WHERE  t.source_team_id = pkg_etl.to_num(l_rows(i).team_id)
          AND    se.source_season = pkg_etl.to_num(l_rows(i).season_id);
        EXCEPTION
          WHEN NO_DATA_FOUND THEN
            log_reject('PLAYERS', l_rows(i).src_row, l_raw, 'UNKNOWN_TEAM_SEASON');
            CONTINUE;
        END;

        -- Reject: gender must be male or female
        l_gender := CASE LOWER(TRIM(l_rows(i).gender)) WHEN 'male' THEN 'M' WHEN 'female' THEN 'F' END;
        IF l_gender IS NULL THEN
          log_reject('PLAYERS', l_rows(i).src_row, l_raw, 'BAD_GENDER');
          CONTINUE;
        END IF;

        -- Fix: impossible height (e.g. 78 cm) becomes NULL, the player is kept
        l_height := pkg_etl.to_num(l_rows(i).height);
        IF l_height IS NOT NULL AND (l_height < 150 OR l_height > 230) THEN
          log_reject('PLAYERS', l_rows(i).src_row, l_raw, 'HEIGHT_OUT_OF_RANGE', 'FIXED',
                     'Height ' || l_height || ' cm is impossible; stored as NULL');
          l_height := NULL;
        END IF;

        -- Fix: unreadable birth date becomes NULL
        l_birth := to_dt(l_rows(i).birthdate);
        IF l_birth IS NULL AND l_rows(i).birthdate IS NOT NULL THEN
          log_reject('PLAYERS', l_rows(i).src_row, l_raw, 'BAD_BIRTH_DATE', 'FIXED',
                     'Birth date ' || l_rows(i).birthdate || ' unreadable; stored as NULL');
        END IF;

        -- Position (NULL if the name is unknown)
        BEGIN
          SELECT position_id INTO l_pos_id
          FROM   positions WHERE position_name = TRIM(l_rows(i).position);
        EXCEPTION
          WHEN NO_DATA_FOUND THEN
            l_pos_id := NULL;
            IF l_rows(i).position IS NOT NULL THEN
              log_reject('PLAYERS', l_rows(i).src_row, l_raw, 'UNKNOWN_POSITION', 'FIXED',
                         'Position "' || l_rows(i).position || '" stored as NULL');
            END IF;
        END;

        -- Same person in another season? Reuse the PLAYERS row, else create it
        BEGIN
          SELECT player_id INTO l_player_id
          FROM   players
          WHERE  first_name = TRIM(l_rows(i).firstname)
          AND    last_name  = TRIM(l_rows(i).lastname)
          AND   (birth_date = l_birth OR (birth_date IS NULL AND l_birth IS NULL));
        EXCEPTION
          WHEN NO_DATA_FOUND THEN
            INSERT INTO players (first_name, last_name, gender, birth_date, nationality, height_cm)
            VALUES (TRIM(l_rows(i).firstname), TRIM(l_rows(i).lastname), l_gender, l_birth,
                    TRIM(l_rows(i).nationality), l_height)
            RETURNING player_id INTO l_player_id;
            l_new_ppl := l_new_ppl + 1;
        END;

        -- The player in this team and season
        BEGIN
          INSERT INTO player_seasons (player_id, team_season_id, source_player_id, shirt_number, position_id)
          VALUES (l_player_id, l_ts_id, pkg_etl.to_num(l_rows(i).player_id),
                  pkg_etl.to_num(l_rows(i).shirt_number), l_pos_id);
          l_ps := l_ps + 1;
        EXCEPTION
          WHEN DUP_VAL_ON_INDEX THEN
            log_reject('PLAYERS', l_rows(i).src_row, l_raw, 'DUPLICATE_PLAYER_SEASON');
        END;
      END LOOP;
    END LOOP;
    CLOSE c_players;

    end_step('PLAYERS', l_read, l_new_ppl || ' people, ' || l_ps || ' player seasons');
  END load_players;

  -- -------------------------------------------------------------------
  -- 3. Matches: the CSV has one row per team (home and away); they are
  --    combined into one MATCHES row. BULK COLLECT + FORALL.
  -- -------------------------------------------------------------------
  PROCEDURE load_matches IS
    CURSOR c_matches IS
      SELECT x.*, se.season_id AS db_season_id, c.competition_id AS db_comp_id,
             th.team_id AS db_home_id, ta.team_id AS db_away_id
      FROM (SELECT season_id, match_id,
                   MAX(league_gender)     AS league_gender,
                   MAX(competition_stage) AS stage,
                   MAX(match_day)         AS match_day,
                   MAX(date_time)         AS date_time,
                   MAX(spectators)        AS spectators,
                   MAX(match_duration)    AS duration,
                   MAX(CASE WHEN home_away = 'home' THEN team_id END) AS home_team,
                   MAX(CASE WHEN home_away = 'away' THEN team_id END) AS away_team,
                   MAX(CASE WHEN home_away = 'home' THEN set_won END) AS home_sets,
                   MAX(CASE WHEN home_away = 'away' THEN set_won END) AS away_sets,
                   COUNT(*) AS row_cnt
            FROM   stg_matches
            GROUP  BY season_id, match_id) x
      LEFT JOIN seasons se     ON se.source_season = pkg_etl.to_num(x.season_id)
      LEFT JOIN competitions c ON c.gender_code = DECODE(x.league_gender, 'Men', 'M', 'Women', 'W')
      LEFT JOIN teams th       ON th.source_team_id = pkg_etl.to_num(x.home_team)
      LEFT JOIN teams ta       ON ta.source_team_id = pkg_etl.to_num(x.away_team);

    TYPE t_src  IS TABLE OF c_matches%ROWTYPE;
    TYPE t_good IS TABLE OF matches%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_raw  IS TABLE OF VARCHAR2(4000) INDEX BY PLS_INTEGER;
    l_src     t_src;
    l_good    t_good;
    l_raw_ok  t_raw;
    l_rec     matches%ROWTYPE;
    l_empty   matches%ROWTYPE;          -- all fields NULL, used to clear l_rec
    l_raw     VARCHAR2(4000);
    l_reason  VARCHAR2(40);
    l_read    PLS_INTEGER;
    l_loaded  PLS_INTEGER := 0;
    l_failed  PLS_INTEGER;
    n         PLS_INTEGER;
  BEGIN
    start_step;
    SELECT COUNT(*) INTO l_read FROM stg_matches;

    OPEN c_matches;
    LOOP
      FETCH c_matches BULK COLLECT INTO l_src LIMIT c_batch;
      EXIT WHEN l_src.COUNT = 0;
      l_good.DELETE;
      l_raw_ok.DELETE;
      n := 0;

      FOR i IN 1 .. l_src.COUNT LOOP
        l_raw := l_src(i).season_id || ',' || l_src(i).match_id || ',' || l_src(i).date_time || ',' ||
                 l_src(i).home_team || ' vs ' || l_src(i).away_team || ',' ||
                 l_src(i).home_sets || '-' || l_src(i).away_sets;

        l_rec := l_empty;
        l_rec.season_id       := l_src(i).db_season_id;
        l_rec.source_match_id := pkg_etl.to_num(l_src(i).match_id);
        l_rec.competition_id  := l_src(i).db_comp_id;
        l_rec.stage           := l_src(i).stage;
        l_rec.match_day       := pkg_etl.to_num(l_src(i).match_day);     -- NULL for playoffs: correct
        l_rec.match_date      := to_dt(l_src(i).date_time);
        l_rec.spectators      := pkg_etl.to_num(l_src(i).spectators);
        l_rec.duration_min    := pkg_etl.to_num(l_src(i).duration);
        l_rec.home_team_id    := l_src(i).db_home_id;
        l_rec.away_team_id    := l_src(i).db_away_id;
        l_rec.home_sets_won   := pkg_etl.to_num(l_src(i).home_sets);
        l_rec.away_sets_won   := pkg_etl.to_num(l_src(i).away_sets);

        l_reason := CASE
          WHEN l_src(i).row_cnt <> 2
            OR l_src(i).home_team IS NULL OR l_src(i).away_team IS NULL THEN 'INCOMPLETE_MATCH'
          WHEN l_rec.season_id IS NULL                                  THEN 'UNKNOWN_SEASON'
          WHEN l_rec.competition_id IS NULL                             THEN 'UNKNOWN_COMPETITION'
          WHEN l_rec.home_team_id IS NULL OR l_rec.away_team_id IS NULL THEN 'UNKNOWN_TEAM'
          WHEN l_rec.match_date IS NULL                                 THEN 'BAD_DATE'
          WHEN l_rec.home_sets_won IS NULL OR l_rec.away_sets_won IS NULL THEN 'BAD_NUMBER'
        END;

        IF l_reason IS NOT NULL THEN
          -- both CSV rows of the match are rejected
          log_reject('MATCHES', NULL, l_raw, l_reason);
          g_step_rej := g_step_rej + l_src(i).row_cnt - 1;
        ELSE
          n := n + 1;
          l_good(n)   := l_rec;
          l_raw_ok(n) := l_raw;
        END IF;
      END LOOP;

      l_failed := 0;
      BEGIN
        FORALL j IN 1 .. n SAVE EXCEPTIONS
          INSERT INTO matches VALUES l_good(j);
      EXCEPTION
        WHEN e_bulk_errors THEN            -- rows refused by a constraint
          l_failed := SQL%BULK_EXCEPTIONS.COUNT;
          FOR k IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            log_reject('MATCHES', NULL, l_raw_ok(SQL%BULK_EXCEPTIONS(k).ERROR_INDEX), 'DB_CONSTRAINT',
                       'REJECTED', SQLERRM(-SQL%BULK_EXCEPTIONS(k).ERROR_CODE));
            g_step_rej := g_step_rej + 1;  -- 2 CSV rows per match
          END LOOP;
      END;
      l_loaded := l_loaded + n - l_failed;
    END LOOP;
    CLOSE c_matches;

    end_step('MATCHES', l_read, l_loaded || ' matches (2 CSV rows per match)');
  END load_matches;

  -- -------------------------------------------------------------------
  -- 4. Sets. Problem handled: set duration 0 or missing -> NULL (FIXED).
  --    Set-based SQL: the rules are simple enough for plain INSERT ... SELECT.
  -- -------------------------------------------------------------------
  PROCEDURE load_sets IS
    l_read   PLS_INTEGER;
    l_loaded PLS_INTEGER;
  BEGIN
    start_step;
    SELECT COUNT(*) INTO l_read FROM stg_sets;

    -- Reject: set whose match or team does not exist
    INSERT INTO load_rejects (load_run_id, source_table, raw_data, reason_code, outcome)
    SELECT g_run_id, 'SETS',
           s.season_id || ',' || s.match_id || ',' || s.team_id || ',set ' || s.set_no,
           'UNKNOWN_MATCH', 'REJECTED'
    FROM   stg_sets s
    WHERE  NOT EXISTS (SELECT 1
                       FROM   matches m
                       JOIN   seasons se ON se.season_id = m.season_id
                       JOIN   teams t    ON t.team_id IN (m.home_team_id, m.away_team_id)
                       WHERE  se.source_season   = pkg_etl.to_num(s.season_id)
                       AND    m.source_match_id  = pkg_etl.to_num(s.match_id)
                       AND    t.source_team_id   = pkg_etl.to_num(s.team_id));
    g_step_rej := g_step_rej + SQL%ROWCOUNT;

    -- Fix: duration 0 or missing is kept as NULL (the set's points are still valid)
    INSERT INTO load_rejects (load_run_id, source_table, raw_data, reason_code, outcome, detail)
    SELECT g_run_id, 'SETS',
           season_id || ',' || match_id || ',' || team_id || ',set ' || set_no || ',duration=' || set_duration,
           CASE WHEN set_duration IS NULL THEN 'MISSING_DURATION' ELSE 'INVALID_DURATION' END,
           'FIXED', 'Set duration stored as NULL'
    FROM   stg_sets
    WHERE  pkg_etl.to_num(set_duration) IS NULL OR pkg_etl.to_num(set_duration) <= 0;
    g_step_fix := g_step_fix + SQL%ROWCOUNT;

    INSERT INTO match_sets (match_id, team_id, set_no, points, duration_min)
    SELECT m.match_id, t.team_id,
           pkg_etl.to_num(s.set_no),
           pkg_etl.to_num(s.pt_set),
           CASE WHEN pkg_etl.to_num(s.set_duration) > 0 THEN pkg_etl.to_num(s.set_duration) END
    FROM   stg_sets s
    JOIN   seasons se ON se.source_season  = pkg_etl.to_num(s.season_id)
    JOIN   matches m  ON m.season_id       = se.season_id
                     AND m.source_match_id = pkg_etl.to_num(s.match_id)
    JOIN   teams t    ON t.source_team_id  = pkg_etl.to_num(s.team_id)
                     AND t.team_id IN (m.home_team_id, m.away_team_id);
    l_loaded := SQL%ROWCOUNT;

    end_step('SETS', l_read, l_loaded || ' sets');
  END load_sets;

  -- -------------------------------------------------------------------
  -- 5. Player match statistics: the big file (32,755 rows).
  --    The cursor FLAGS each row (duplicate number, links found or not);
  --    PL/SQL DECIDES (load, or reject with a reason);
  --    FORALL inserts 1,000 good rows at a time.
  -- -------------------------------------------------------------------
  PROCEDURE load_matchstats IS
    CURSOR c_ms IS
      SELECT s.*,
             ROW_NUMBER() OVER (PARTITION BY s.season_id, s.match_id, s.team_id, s.player_id
                                ORDER BY s.src_row) AS dup_no,
             lp.player_season_id,
             lm.match_id     AS db_match_id,
             lm.home_team_id AS db_home_id,
             lm.away_team_id AS db_away_id,
             lt.team_id      AS db_team_id
      FROM  (SELECT st.*, ROWNUM AS src_row FROM stg_matchstats st) s
      LEFT JOIN (SELECT ps.player_season_id, se.source_season, t.source_team_id, ps.source_player_id
                 FROM   player_seasons ps
                 JOIN   team_seasons ts ON ts.team_season_id = ps.team_season_id
                 JOIN   seasons se      ON se.season_id      = ts.season_id
                 JOIN   teams t         ON t.team_id         = ts.team_id) lp
             ON  lp.source_season    = pkg_etl.to_num(s.season_id)
             AND lp.source_team_id   = pkg_etl.to_num(s.team_id)
             AND lp.source_player_id = pkg_etl.to_num(s.player_id)
      LEFT JOIN (SELECT m.match_id, se.source_season, m.source_match_id, m.home_team_id, m.away_team_id
                 FROM   matches m JOIN seasons se ON se.season_id = m.season_id) lm
             ON  lm.source_season   = pkg_etl.to_num(s.season_id)
             AND lm.source_match_id = pkg_etl.to_num(s.match_id)
      LEFT JOIN teams lt ON lt.source_team_id = pkg_etl.to_num(s.team_id)
      ORDER BY s.src_row;

    TYPE t_src  IS TABLE OF c_ms%ROWTYPE;
    TYPE t_good IS TABLE OF player_match_stats%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_raw  IS TABLE OF VARCHAR2(4000) INDEX BY PLS_INTEGER;
    l_src    t_src;
    l_good   t_good;
    l_raw_ok t_raw;
    l_rec    player_match_stats%ROWTYPE;
    l_empty  player_match_stats%ROWTYPE;   -- all fields NULL, used to clear l_rec
    l_raw    VARCHAR2(4000);
    l_reason VARCHAR2(40);
    l_read   PLS_INTEGER := 0;
    l_loaded PLS_INTEGER := 0;
    l_failed PLS_INTEGER;
    n        PLS_INTEGER;
  BEGIN
    start_step;
    OPEN c_ms;
    LOOP
      FETCH c_ms BULK COLLECT INTO l_src LIMIT c_batch;
      EXIT WHEN l_src.COUNT = 0;
      l_good.DELETE;
      l_raw_ok.DELETE;
      n := 0;

      FOR i IN 1 .. l_src.COUNT LOOP
        l_read := l_read + 1;
        l_raw := 'season=' || l_src(i).season_id || ',match=' || l_src(i).match_id ||
                 ',team=' || l_src(i).team_id || ',player=' || l_src(i).player_id ||
                 ',pts=' || l_src(i).pt_tot || ',serves=' || l_src(i).serv_tot || '/' || l_src(i).serv_err ||
                 ',rec=' || l_src(i).rec_tot || '/' || l_src(i).rec_err ||
                 ',att=' || l_src(i).att_tot || '/' || l_src(i).att_err || '/' ||
                 l_src(i).att_blo || '/' || l_src(i).att_pt;

        -- Convert the text values
        l_rec := l_empty;
        l_rec.match_id         := l_src(i).db_match_id;
        l_rec.player_season_id := l_src(i).player_season_id;
        l_rec.team_id          := l_src(i).db_team_id;
        l_rec.vote             := pkg_etl.to_num(l_src(i).vote);          -- empty = no rating: kept as NULL
        l_rec.pt_tot           := pkg_etl.to_num(l_src(i).pt_tot);
        l_rec.pt_bp            := pkg_etl.to_num(l_src(i).pt_bp);
        l_rec.pt_profloss      := pkg_etl.to_num(l_src(i).pt_profloss);   -- negative is valid
        l_rec.serv_tot         := pkg_etl.to_num(l_src(i).serv_tot);
        l_rec.serv_err         := pkg_etl.to_num(l_src(i).serv_err);
        l_rec.serv_pt          := pkg_etl.to_num(l_src(i).serv_pt);
        l_rec.rec_tot          := pkg_etl.to_num(l_src(i).rec_tot);
        l_rec.rec_err          := pkg_etl.to_num(l_src(i).rec_err);
        l_rec.rec_pos_pct      := pkg_etl.to_num(l_src(i).rec_pos);
        l_rec.rec_perf_pct     := pkg_etl.to_num(l_src(i).rec_per);
        l_rec.att_tot          := pkg_etl.to_num(l_src(i).att_tot);
        l_rec.att_err          := pkg_etl.to_num(l_src(i).att_err);
        l_rec.att_blo          := pkg_etl.to_num(l_src(i).att_blo);
        l_rec.att_pt           := pkg_etl.to_num(l_src(i).att_pt);
        l_rec.att_pct          := pkg_etl.to_num(l_src(i).att_per);
        l_rec.blo_pt           := pkg_etl.to_num(l_src(i).blo_pt);
        l_rec.entered_by       := g_user_id;
        l_rec.entered_at       := SYSTIMESTAMP;

        -- Decide: first matching rule wins
        l_reason := CASE
          WHEN l_src(i).dup_no > 1                   THEN 'DUPLICATE_ROW'
          WHEN l_rec.player_season_id IS NULL        THEN 'UNKNOWN_PLAYER'
          WHEN l_rec.match_id IS NULL                THEN 'UNKNOWN_MATCH'
          WHEN l_rec.team_id IS NULL                 THEN 'UNKNOWN_TEAM'
          WHEN l_rec.team_id NOT IN (l_src(i).db_home_id, l_src(i).db_away_id)
                                                     THEN 'TEAM_NOT_IN_MATCH'
          WHEN l_rec.pt_tot IS NULL OR l_rec.serv_tot IS NULL OR l_rec.serv_err IS NULL
            OR l_rec.serv_pt IS NULL OR l_rec.rec_tot IS NULL OR l_rec.rec_err IS NULL
            OR l_rec.att_tot IS NULL OR l_rec.att_err IS NULL OR l_rec.att_blo IS NULL
            OR l_rec.att_pt IS NULL OR l_rec.blo_pt IS NULL OR l_rec.pt_bp IS NULL
            OR l_rec.pt_profloss IS NULL OR l_rec.rec_pos_pct IS NULL
            OR l_rec.rec_perf_pct IS NULL OR l_rec.att_pct IS NULL
                                                     THEN 'BAD_NUMBER'
          WHEN LEAST(l_rec.pt_tot, l_rec.pt_bp, l_rec.serv_tot, l_rec.serv_err, l_rec.serv_pt,
                     l_rec.rec_tot, l_rec.rec_err, l_rec.att_tot, l_rec.att_err,
                     l_rec.att_blo, l_rec.att_pt, l_rec.blo_pt) < 0
                                                     THEN 'NEGATIVE_COUNT'
          WHEN l_rec.serv_err + l_rec.serv_pt > l_rec.serv_tot THEN 'SERVE_SUM_GT_TOTAL'
          WHEN l_rec.rec_err > l_rec.rec_tot                   THEN 'RECEPTION_ERR_GT_TOTAL'
          WHEN l_rec.att_err + l_rec.att_blo + l_rec.att_pt > l_rec.att_tot
                                                               THEN 'ATTACK_SUM_GT_TOTAL'
        END;

        IF l_reason IS NOT NULL THEN
          log_reject('MATCHSTATS', l_src(i).src_row, l_raw, l_reason);
        ELSE
          -- Derived values (the trigger added on Day 2 calculates the same)
          IF l_rec.att_tot > 0 THEN
            l_rec.attack_eff := ROUND((l_rec.att_pt - l_rec.att_err - l_rec.att_blo) / l_rec.att_tot, 3);
          END IF;
          IF l_rec.serv_tot > 0 THEN
            l_rec.serve_err_rate := ROUND(l_rec.serv_err / l_rec.serv_tot, 3);
          END IF;
          n := n + 1;
          l_good(n)   := l_rec;
          l_raw_ok(n) := l_raw;
        END IF;
      END LOOP;

      -- Insert the good rows of this batch in one go
      l_failed := 0;
      BEGIN
        FORALL j IN 1 .. n SAVE EXCEPTIONS
          INSERT INTO player_match_stats VALUES l_good(j);
      EXCEPTION
        WHEN e_bulk_errors THEN            -- rows refused by a constraint are logged, not lost
          l_failed := SQL%BULK_EXCEPTIONS.COUNT;
          FOR k IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            log_reject('MATCHSTATS', NULL, l_raw_ok(SQL%BULK_EXCEPTIONS(k).ERROR_INDEX), 'DB_CONSTRAINT',
                       'REJECTED', SQLERRM(-SQL%BULK_EXCEPTIONS(k).ERROR_CODE));
          END LOOP;
      END;
      l_loaded := l_loaded + n - l_failed;
    END LOOP;
    CLOSE c_ms;

    end_step('MATCHSTATS', l_read, l_loaded || ' player match stats');
  END load_matchstats;

  -- -------------------------------------------------------------------
  -- 6. Season totals per player, rebuilt once after the load
  -- -------------------------------------------------------------------
  PROCEDURE rebuild_summary IS
  BEGIN
    DELETE FROM player_season_summary;
    INSERT INTO player_season_summary
      (player_season_id, matches_played, total_points, total_attacks, total_kills,
       total_att_err, total_att_blo, total_serves, total_serve_err, total_aces,
       total_blocks, avg_attack_eff, last_updated)
    SELECT player_season_id, COUNT(*), SUM(pt_tot), SUM(att_tot), SUM(att_pt),
           SUM(att_err), SUM(att_blo), SUM(serv_tot), SUM(serv_err), SUM(serv_pt),
           SUM(blo_pt),
           ROUND((SUM(att_pt) - SUM(att_err) - SUM(att_blo)) / NULLIF(SUM(att_tot), 0), 3),
           SYSTIMESTAMP
    FROM   player_match_stats
    GROUP  BY player_season_id;
    say(RPAD('SUMMARY', 15) || ' ' || SQL%ROWCOUNT || ' player-season totals rebuilt');
  END rebuild_summary;

  -- -------------------------------------------------------------------
  -- Report: totals and every reject / fix reason of a load run
  -- -------------------------------------------------------------------
  PROCEDURE print_report(p_load_run_id IN NUMBER DEFAULT NULL) IS
    CURSOR c_reasons(cp_run_id NUMBER) IS
      SELECT source_table, reason_code, outcome, COUNT(*) AS cnt
      FROM   load_rejects
      WHERE  load_run_id = cp_run_id
      GROUP  BY source_table, reason_code, outcome
      ORDER  BY outcome DESC, cnt DESC;

    l_run   load_runs%ROWTYPE;
    l_user  app_users.username%TYPE;
    l_id    NUMBER := p_load_run_id;
  BEGIN
    IF l_id IS NULL THEN
      SELECT MAX(load_run_id) INTO l_id FROM load_runs;
    END IF;

    BEGIN
      SELECT * INTO l_run FROM load_runs WHERE load_run_id = l_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        say('No load run found.');
        RETURN;
    END;

    SELECT MAX(username) INTO l_user FROM app_users WHERE user_id = l_run.run_by;

    say('------------------------------------------------------------');
    say('Load run ' || l_run.load_run_id || ' by ' || l_user ||
        '  status ' || l_run.status ||
        '  started ' || TO_CHAR(l_run.started_at, 'DD-MON-YYYY HH24:MI:SS'));
    say('Rows read ....... ' || LPAD(l_run.rows_read, 7));
    say('Rows loaded ..... ' || LPAD(l_run.rows_loaded, 7));
    say('Rows rejected ... ' || LPAD(l_run.rows_rejected, 7));
    say('Rows fixed ...... ' || LPAD(l_run.rows_fixed, 7) || '  (loaded after a correction)');
    say('By reason:');
    FOR r IN c_reasons(l_id) LOOP
      say('  ' || RPAD(r.outcome, 9) || RPAD(r.source_table, 11) ||
          RPAD(r.reason_code, 26, '.') || LPAD(r.cnt, 6));
    END LOOP;
    say('------------------------------------------------------------');
  END print_report;

  -- -------------------------------------------------------------------
  -- Main entry point
  -- -------------------------------------------------------------------
  PROCEDURE run_load(p_user_id IN NUMBER, p_reset IN BOOLEAN DEFAULT FALSE) IS
    l_count PLS_INTEGER;
    l_start TIMESTAMP := SYSTIMESTAMP;
  BEGIN
    g_run_id := NULL;
    check_permission(p_user_id);
    g_user_id := p_user_id;

    SELECT COUNT(*) INTO l_count FROM teams;
    IF l_count > 0 AND NOT p_reset THEN
      RAISE_APPLICATION_ERROR(-20020,
        'Data is already loaded. Use pkg_etl.run_load(p_user_id => ' || p_user_id ||
        ', p_reset => TRUE) to load it again.');
    END IF;

    -- The run is recorded first, so it is kept even if the load fails
    INSERT INTO load_runs (run_by, status) VALUES (p_user_id, 'RUNNING')
    RETURNING load_run_id INTO g_run_id;
    COMMIT;

    g_bulk_loading := TRUE;
    g_tot_read := 0;
    g_tot_rej  := 0;
    g_tot_fix  := 0;

    say('Load run ' || g_run_id || ' started ' || TO_CHAR(l_start, 'DD-MON-YYYY HH24:MI:SS'));
    IF p_reset THEN
      reset_data;
    END IF;

    load_teams;
    load_players;
    load_matches;
    load_sets;
    load_matchstats;
    rebuild_summary;

    UPDATE load_runs
    SET    status        = 'COMPLETED',
           finished_at   = SYSTIMESTAMP,
           rows_read     = g_tot_read,
           rows_loaded   = g_tot_read - g_tot_rej,
           rows_rejected = g_tot_rej,
           rows_fixed    = g_tot_fix
    WHERE  load_run_id = g_run_id;
    COMMIT;
    g_bulk_loading := FALSE;

    say('Finished in ' ||
        ROUND(EXTRACT(MINUTE FROM (SYSTIMESTAMP - l_start)) * 60 +
              EXTRACT(SECOND FROM (SYSTIMESTAMP - l_start))) ||
        ' s (BULK COLLECT LIMIT ' || c_batch || ', FORALL ... SAVE EXCEPTIONS)');
    print_report(g_run_id);

  EXCEPTION
    WHEN OTHERS THEN
      g_bulk_loading := FALSE;
      ROLLBACK;                                  -- nothing half-loaded stays behind
      IF g_run_id IS NOT NULL THEN
        UPDATE load_runs SET status = 'FAILED', finished_at = SYSTIMESTAMP
        WHERE  load_run_id = g_run_id;
        COMMIT;
        say('Load run ' || g_run_id || ' FAILED: ' || SQLERRM);
      END IF;
      RAISE;
  END run_load;

END pkg_etl;
/
