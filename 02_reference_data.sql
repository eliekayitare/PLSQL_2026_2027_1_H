-- =====================================================================
-- 02_reference_data.sql
-- Starting data: health profiles, roles, Nutri-Score grades, users, limits
-- Run as: FOOD_ADMIN
-- =====================================================================

INSERT INTO health_profiles VALUES ('HEALTHY',      'No health condition',  22.5, 1.5);
INSERT INTO health_profiles VALUES ('DIABETES',     'Stricter sugar limit',  5.0, 1.5);
INSERT INTO health_profiles VALUES ('HYPERTENSION', 'Stricter salt limit',  22.5, 0.3);
INSERT INTO health_profiles VALUES ('OBESITY',      'Moderate sugar limit', 12.5, 1.5);

INSERT INTO roles (role_name) VALUES ('INSPECTOR');
INSERT INTO roles (role_name) VALUES ('NUTRITIONIST');
INSERT INTO roles (role_name) VALUES ('CONSUMER');
INSERT INTO roles (role_name) VALUES ('ADMIN');

INSERT INTO nutriscore_grades VALUES ('A', 'Best nutritional quality');
INSERT INTO nutriscore_grades VALUES ('B', 'Good nutritional quality');
INSERT INTO nutriscore_grades VALUES ('C', 'Average nutritional quality');
INSERT INTO nutriscore_grades VALUES ('D', 'Poor nutritional quality');
INSERT INTO nutriscore_grades VALUES ('E', 'Lowest nutritional quality');

INSERT INTO users (username, full_name, role_id)
  SELECT 'admin1', 'System Admin', role_id FROM roles WHERE role_name = 'ADMIN';
INSERT INTO users (username, full_name, role_id)
  SELECT 'inspector1', 'Food Inspector', role_id FROM roles WHERE role_name = 'INSPECTOR';
INSERT INTO users (username, full_name, role_id)
  SELECT 'nutri1', 'Nutritionist', role_id FROM roles WHERE role_name = 'NUTRITIONIST';
INSERT INTO users (username, full_name, role_id)
  SELECT 'consumer1', 'Consumer', role_id FROM roles WHERE role_name = 'CONSUMER';

-- Common "high" thresholds per 100 g (traffic-light labelling); nutritionist can change them
INSERT INTO nutrient_limits (nutrient_code, max_g_per_100g, updated_by)
  SELECT 'SUGAR', 22.5, user_id FROM users WHERE username = 'nutri1';
INSERT INTO nutrient_limits (nutrient_code, max_g_per_100g, updated_by)
  SELECT 'SALT', 1.5, user_id FROM users WHERE username = 'nutri1';
INSERT INTO nutrient_limits (nutrient_code, max_g_per_100g, updated_by)
  SELECT 'FAT', 17.5, user_id FROM users WHERE username = 'nutri1';

COMMIT;