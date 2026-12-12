# Fixes made while running the project on Oracle 21c XE

The scripts were first executed against a live Oracle database (21c XE, pluggable database XEPDB1). These problems were found and fixed:

| File | Problem | Fix |
| --- | --- | --- |
| sql/08_views_ai.sql | `COMMENT ON VIEW` is not valid Oracle syntax (ORA-32594) | Changed to `COMMENT ON TABLE` |
| sql/03_security_pkg.sql | Private function `hash_password` was called inside INSERT statements (PLS-00231) | Hash is computed into a variable first |
| sql/03_security_pkg.sql | `login` updated APP_USERS using a function that reads APP_USERS (ORA-04091 mutating table) | User id is read into a variable first |
| sql/06_etl_pkg.sql | `SQLERRM` used inside SQL; collection and cursor both named `c_stage` | Copied SQLERRM to a variable; renamed collection to `c_stg` |
| sql/09_user_api_pkg.sql | Function `current_user_id` called as a statement (PLS-00221) | Wrapped in an IF test |
| sql/07_external_table.sql | CSV uses carriage-return-only line endings (KUP-04020); COMMENT on an external table is rejected (ORA-30657) | `RECORDS DELIMITED BY 0x'0D'`; removed the COMMENT |
| streamlit_app.py, python/ask_system.py | Reader and writer accounts could not find objects owned by the schema (ORA-06550) | Connections set `current_schema` from `CYBER_SCHEMA` (default `CYBER_OWNER`) |

Added helper scripts: `sql/00_dba_setup_local_xe.sql` (one-time DBA setup for a local XE), `sql/create_admin_and_user.sql` (first admin plus a presentation user).

Verified result: one import batch, 451,581 rows loaded, 0 rejected, 108,030 retained duplicates.
