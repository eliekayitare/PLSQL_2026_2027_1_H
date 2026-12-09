-- =====================================================================
-- File 02: reference data (roles, categories, locations, settings)
-- Run after 01_create_tables.sql
-- =====================================================================
INSERT INTO roles (role_name, description) VALUES ('USER',  'Manages own habits, alarms, goals and logs');
INSERT INTO roles (role_name, description) VALUES ('COACH', 'Views assigned users progress and sends encouragement');
INSERT INTO roles (role_name, description) VALUES ('ADMIN', 'Manages users, roles, data loads, settings and history');

INSERT INTO categories (category_name) VALUES ('Health');
INSERT INTO categories (category_name) VALUES ('Fitness');
INSERT INTO categories (category_name) VALUES ('Study');
INSERT INTO categories (category_name) VALUES ('Work');
INSERT INTO categories (category_name) VALUES ('Wellbeing');

-- Approximate town centres - check them against a map before loading weather
INSERT INTO locations (location_name, latitude, longitude) VALUES ('Kigali',   -1.9441, 30.0619);
INSERT INTO locations (location_name, latitude, longitude) VALUES ('Huye',     -2.5967, 29.7394);
INSERT INTO locations (location_name, latitude, longitude) VALUES ('Musanze',  -1.4998, 29.6344);

INSERT INTO app_settings VALUES ('MAX_ACTIVE_HABITS',  '10',  'Maximum active habits per user (rule 4)');
INSERT INTO app_settings VALUES ('RAIN_LIMIT_MM',      '0.5', 'An hour with rain at or above this (mm) counts as a rainy hour');
INSERT INTO app_settings VALUES ('RAIN_WARN_PCT',      '25',  'Warn an outdoor alarm if more than this % of hours at that time are rainy (rule 7)');
INSERT INTO app_settings VALUES ('DAILY_RAIN_WARN_MM', '5',   'Warn users when predicted rain for the next day is at least this (mm)');
INSERT INTO app_settings VALUES ('HEAT_LIMIT_C',       '30',  'Temperature above this triggers an outdoor warning (rule 7)');
INSERT INTO app_settings VALUES ('MISSED_STREAK_DAYS', '3',   'Missed days in a row before an alert is created');
INSERT INTO app_settings VALUES ('BLOCK_HOLIDAY_DML',  'Y',   'Block data changes on public holidays (rule 8)');

-- Fixed-date Rwandan public holidays (check against the official calendar and add moveable ones yourself)
INSERT INTO public_holidays VALUES (DATE '2026-12-25', 'Christmas Day');
INSERT INTO public_holidays VALUES (DATE '2026-12-26', 'Boxing Day');
INSERT INTO public_holidays VALUES (DATE '2027-01-01', 'New Year''s Day');
INSERT INTO public_holidays VALUES (DATE '2027-01-02', 'Day after New Year');
INSERT INTO public_holidays VALUES (DATE '2027-02-01', 'National Heroes Day');
INSERT INTO public_holidays VALUES (DATE '2027-04-07', 'Genocide against the Tutsi Memorial Day');
INSERT INTO public_holidays VALUES (DATE '2027-05-01', 'Labour Day');
INSERT INTO public_holidays VALUES (DATE '2027-07-01', 'Independence Day');
INSERT INTO public_holidays VALUES (DATE '2027-07-04', 'Liberation Day');
INSERT INTO public_holidays VALUES (DATE '2027-08-15', 'Assumption Day');

COMMIT;
