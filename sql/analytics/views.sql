-- analytics: one view per question in the proposal, plus a scoped dashboard API.
-- Only CLOSED sessions count. Expected attendance for a session = residents of
-- the village registered on or before that day who are active now, plus anyone
-- who attended it (so a resident deactivated later still counts where they came).

CREATE OR REPLACE VIEW v_village_geo AS
SELECT v.village_id, v.name AS village, c.cell_id, c.name AS cell,
       s.sector_id, s.name AS sector, d.district_id, d.name AS district,
       p.province_id, p.name AS province, v.latitude, v.longitude
  FROM village v
  JOIN cell c     ON c.cell_id = v.cell_id
  JOIN sector s   ON s.sector_id = c.sector_id
  JOIN district d ON d.district_id = s.district_id
  JOIN province p ON p.province_id = d.province_id;

CREATE OR REPLACE VIEW v_session_attendance AS
SELECT s.session_id, s.village_id, s.session_date, TRUNC(s.session_date, 'MM') AS month,
       (SELECT COUNT(*) FROM resident r
         WHERE r.village_id = s.village_id
           AND r.registered_on <= s.session_date
           AND (r.is_active = 'Y'
                OR EXISTS (SELECT 1 FROM attendance a
                            WHERE a.session_id = s.session_id AND a.resident_id = r.resident_id))) AS expected,
       (SELECT COUNT(*) FROM attendance a WHERE a.session_id = s.session_id) AS attended
  FROM umuganda_session s
 WHERE s.status = 'CLOSED';

-- Q1. Monthly attendance rate for each village, cell, sector and district.
CREATE OR REPLACE VIEW v_attendance_rate AS
SELECT sa.month,
       CASE GROUPING_ID(g.district_id, g.sector_id, g.cell_id, g.village_id)
         WHEN 0 THEN 'VILLAGE' WHEN 1 THEN 'CELL' WHEN 3 THEN 'SECTOR'
         WHEN 7 THEN 'DISTRICT' ELSE 'COUNTRY' END AS area_level,
       g.district_id, g.district, g.sector_id, g.sector, g.cell_id, g.cell, g.village_id, g.village,
       COUNT(*) AS sessions,
       SUM(sa.expected) AS expected,
       SUM(sa.attended) AS attended,
       ROUND(100 * SUM(sa.attended) / NULLIF(SUM(sa.expected), 0), 1) AS rate_pct
  FROM v_session_attendance sa
  JOIN v_village_geo g ON g.village_id = sa.village_id
 GROUP BY sa.month, ROLLUP((g.district_id, g.district), (g.sector_id, g.sector),
                           (g.cell_id, g.cell), (g.village_id, g.village));

-- Q2. Residents who missed three or more sessions in a row.
CREATE OR REPLACE VIEW v_resident_session AS
SELECT r.resident_id, r.village_id, s.session_id, s.session_date,
       CASE WHEN a.resident_id IS NULL THEN 'N' ELSE 'Y' END AS attended
  FROM resident r
  JOIN umuganda_session s
    ON s.village_id = r.village_id AND s.status = 'CLOSED' AND s.session_date >= r.registered_on
  LEFT JOIN attendance a ON a.session_id = s.session_id AND a.resident_id = r.resident_id;

CREATE OR REPLACE VIEW v_missed_streak AS
SELECT m.resident_id, r.full_name, r.is_active, g.village, g.cell, g.sector, g.district,
       m.first_missed, m.last_missed, m.missed_in_row,
       CASE WHEN m.last_missed = (SELECT MAX(s.session_date) FROM umuganda_session s
                                   WHERE s.village_id = r.village_id AND s.status = 'CLOSED')
            THEN 'Y' ELSE 'N' END AS still_missing
  FROM v_resident_session
       MATCH_RECOGNIZE (
         PARTITION BY resident_id
         ORDER BY session_date
         MEASURES FIRST(miss.session_date) AS first_missed,
                  LAST(miss.session_date)  AS last_missed,
                  COUNT(miss.*)            AS missed_in_row
         ONE ROW PER MATCH
         PATTERN (miss{3,})
         DEFINE miss AS attended = 'N'
       ) m
  JOIN resident r     ON r.resident_id = m.resident_id
  JOIN v_village_geo g ON g.village_id = r.village_id;

-- Q3. Planned tasks completed, by district and month.
CREATE OR REPLACE VIEW v_task_completion AS
SELECT g.district, TRUNC(s.session_date, 'MM') AS month,
       COUNT(*) AS planned_tasks,
       COUNT(CASE WHEN t.status = 'COMPLETED' THEN 1 END) AS completed,
       COUNT(CASE WHEN t.status = 'NOT_DONE' THEN 1 END)  AS not_done,
       ROUND(100 * COUNT(CASE WHEN t.status = 'COMPLETED' THEN 1 END) / COUNT(*), 1) AS completed_pct
  FROM session_task t
  JOIN umuganda_session s ON s.session_id = t.session_id
  JOIN v_village_geo g    ON g.village_id = s.village_id
 WHERE s.status = 'CLOSED'
 GROUP BY g.district, TRUNC(s.session_date, 'MM');

-- Q4a. Which materials are used most.
CREATE OR REPLACE VIEW v_material_usage AS
SELECT m.name AS material, m.unit,
       COUNT(*) AS sessions_using,
       SUM(sm.qty_used) AS total_used,
       SUM(sm.qty_allocated) AS total_allocated,
       ROUND(100 * SUM(sm.qty_used) / NULLIF(SUM(sm.qty_allocated), 0), 1) AS used_of_allocated_pct,
       RANK() OVER (ORDER BY COUNT(*) DESC) AS rank_by_sessions
  FROM session_material sm
  JOIN material m ON m.material_id = sm.material_id
 WHERE sm.qty_used > 0
 GROUP BY m.name, m.unit;

-- Q4b. Where shortages occur: less was allocated than the session asked for.
CREATE OR REPLACE VIEW v_material_shortage AS
SELECT g.district, g.sector, m.name AS material, m.unit,
       COUNT(*) AS sessions_short,
       SUM(sm.qty_requested) AS requested,
       SUM(sm.qty_allocated) AS allocated,
       SUM(sm.qty_requested - sm.qty_allocated) AS shortfall
  FROM session_material sm
  JOIN material m         ON m.material_id = sm.material_id
  JOIN umuganda_session s ON s.session_id = sm.session_id
  JOIN v_village_geo g    ON g.village_id = s.village_id
 WHERE sm.qty_requested > sm.qty_allocated
 GROUP BY g.district, g.sector, m.name, m.unit;

-- Q5. Which challenges are reported most often, and where.
CREATE OR REPLACE VIEW v_challenge_hotspots AS
SELECT ct.label AS challenge, g.district, g.sector,
       COUNT(*) AS reports,
       SUM(COUNT(*)) OVER (PARTITION BY ct.label) AS national_reports,
       RANK() OVER (PARTITION BY ct.label ORDER BY COUNT(*) DESC) AS rank_in_challenge
  FROM session_challenge sc
  JOIN challenge_type ct  ON ct.code = sc.challenge_code
  JOIN umuganda_session s ON s.session_id = sc.session_id
  JOIN v_village_geo g    ON g.village_id = s.village_id
 GROUP BY ct.label, g.district, g.sector;

-- Q6. Expected attendance next month per district: a least-squares line
-- through the district's monthly rate (REGR_*), clamped to 0..100%, falling
-- back to the plain average with fewer than three months; applied to today's
-- active residents in the villages that hold sessions.
CREATE OR REPLACE VIEW v_attendance_forecast AS
WITH dm AS (
  SELECT district_id, district, month, attended / NULLIF(expected, 0) AS rate,
         MONTHS_BETWEEN(month, MIN(month) OVER ()) AS idx
    FROM v_attendance_rate
   WHERE area_level = 'DISTRICT'
),
fit AS (
  SELECT district_id, district, COUNT(*) AS months_of_history,
         MAX(month) AS last_month, MAX(idx) AS last_idx,
         REGR_SLOPE(rate, idx) AS slope, REGR_INTERCEPT(rate, idx) AS intercept,
         REGR_R2(rate, idx) AS r2, AVG(rate) AS avg_rate
    FROM dm
   GROUP BY district_id, district
),
pop AS (
  SELECT g.district_id, COUNT(*) AS active_residents
    FROM resident r
    JOIN v_village_geo g ON g.village_id = r.village_id
   WHERE r.is_active = 'Y'
     AND EXISTS (SELECT 1 FROM umuganda_session s WHERE s.village_id = r.village_id)
   GROUP BY g.district_id
)
SELECT f.district, ADD_MONTHS(f.last_month, 1) AS forecast_month, f.months_of_history,
       ROUND(100 * f.avg_rate, 1) AS avg_rate_pct,
       ROUND(100 * f.slope, 2) AS trend_pct_per_month,
       ROUND(f.r2, 2) AS r2,
       ROUND(100 * LEAST(1, GREATEST(0,
         CASE WHEN f.months_of_history >= 3 THEN f.intercept + f.slope * (f.last_idx + 1)
              ELSE f.avg_rate END)), 1) AS forecast_rate_pct,
       p.active_residents,
       ROUND(p.active_residents * LEAST(1, GREATEST(0,
         CASE WHEN f.months_of_history >= 3 THEN f.intercept + f.slope * (f.last_idx + 1)
              ELSE f.avg_rate END))) AS expected_attendees
  FROM fit f
  JOIN pop p ON p.district_id = f.district_id;

CREATE OR REPLACE PACKAGE dashboard_pkg AS
  -- Attendance rates for every area inside the officer's sector or district
  -- (admins see the country). Optional month filter.
  FUNCTION attendance(p_actor_id NUMBER, p_month DATE DEFAULT NULL) RETURN SYS_REFCURSOR;

  -- Reports waiting for this officer's decision.
  FUNCTION pending_reports(p_actor_id NUMBER) RETURN SYS_REFCURSOR;
END dashboard_pkg;
/

CREATE OR REPLACE PACKAGE BODY dashboard_pkg AS
  FUNCTION attendance(p_actor_id NUMBER, p_month DATE DEFAULT NULL) RETURN SYS_REFCURSOR IS
    u   sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'AREA_OFFICER,ADMIN', 'VIEW_DASHBOARD');
    cur SYS_REFCURSOR;
  BEGIN
    OPEN cur FOR
      SELECT * FROM v_attendance_rate r
       WHERE (p_month IS NULL OR r.month = TRUNC(p_month, 'MM'))
         AND (u.role = 'ADMIN'
              OR (u.district_id IS NOT NULL AND r.district_id = u.district_id)
              OR (u.sector_id IS NOT NULL AND r.sector_id = u.sector_id))
       ORDER BY r.month, r.district, r.sector NULLS FIRST, r.cell NULLS FIRST, r.village NULLS FIRST;
    RETURN cur;
  END;

  FUNCTION pending_reports(p_actor_id NUMBER) RETURN SYS_REFCURSOR IS
    u   sec_pkg.t_user := sec_pkg.require_role(p_actor_id, 'AREA_OFFICER', 'VIEW_PENDING_REPORTS');
    cur SYS_REFCURSOR;
  BEGIN
    OPEN cur FOR
      SELECT rp.session_id, s.session_date, g.district, g.sector, g.cell, g.village, rp.submitted_at
        FROM session_report rp
        JOIN umuganda_session s ON s.session_id = rp.session_id
        JOIN v_village_geo g    ON g.village_id = s.village_id
       WHERE rp.status = 'SUBMITTED'
         AND (g.district_id = u.district_id OR g.sector_id = u.sector_id)
       ORDER BY rp.submitted_at;
    RETURN cur;
  END;
END dashboard_pkg;
/
