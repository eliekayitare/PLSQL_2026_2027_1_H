-- Run after 01_schema.sql. Roles are defined here; no fictional owners are
-- created for NYC property records.
INSERT INTO sl_roles (role_code, role_name) VALUES ('OWNER','Property Owner');
INSERT INTO sl_roles (role_code, role_name) VALUES ('INSPECTOR','Building Inspector');
INSERT INTO sl_roles (role_code, role_name) VALUES ('REVIEWER','Independent Review Officer');
INSERT INTO sl_roles (role_code, role_name) VALUES ('SUPERVISOR','Supervisor');
COMMIT;
SELECT role_id, role_code, role_name FROM sl_roles ORDER BY role_id;
