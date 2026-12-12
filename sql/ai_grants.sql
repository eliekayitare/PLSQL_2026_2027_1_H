-- The AI assistant reads only these views (as UMUGANDA_AI). No table, no
-- package: it cannot change data even if asked to.
GRANT SELECT ON v_village_geo        TO umuganda_ai;
GRANT SELECT ON v_attendance_rate    TO umuganda_ai;
GRANT SELECT ON v_missed_streak      TO umuganda_ai;
GRANT SELECT ON v_task_completion    TO umuganda_ai;
GRANT SELECT ON v_material_usage     TO umuganda_ai;
GRANT SELECT ON v_material_shortage  TO umuganda_ai;
GRANT SELECT ON v_challenge_hotspots TO umuganda_ai;
GRANT SELECT ON v_forecast           TO umuganda_ai;
