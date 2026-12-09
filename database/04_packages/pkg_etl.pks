-- =====================================================================
-- CourtEdge - PKG_ETL specification
-- Moves data from the external staging tables (STG_*) into the
-- CourtEdge tables, checks every row, keeps rejected rows with a reason
-- in LOAD_REJECTS, and prints a load report.
-- Run as COURTEDGE (F5), before pkg_etl.pkb.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_etl AS

  -- TRUE while the historical load runs. Triggers (Day 2) check it so that
  -- loading 32,755 old rows does not create thousands of alerts.
  g_bulk_loading BOOLEAN := FALSE;

  -- Raised by FORALL ... SAVE EXCEPTIONS when some rows fail
  e_bulk_errors EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bulk_errors, -24381);

  -- Converts CSV text such as '16.0' or '-1.0' to a number; NULL if it is not a number.
  -- Public so it can be used inside SQL statements.
  FUNCTION to_num(p_text IN VARCHAR2) RETURN NUMBER;

  -- Main entry point.
  --   p_user_id : CourtEdge user running the load (needs the RUN_LOAD permission)
  --   p_reset   : TRUE = delete previously loaded data first and load again
  PROCEDURE run_load(p_user_id IN NUMBER, p_reset IN BOOLEAN DEFAULT FALSE);

  -- Prints the report of a load run (default: the latest one)
  PROCEDURE print_report(p_load_run_id IN NUMBER DEFAULT NULL);

END pkg_etl;
/
