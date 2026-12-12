"""Mutation testing for the rule code: break one line at a time, recompile
only the unit that holds it, run the tests, and expect them to fail.

    python3 tests/mutate.py          (database installed and loaded)
"""

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONN = "umuganda/umuganda_app@//localhost/FREEPDB1"

# Mutants that cannot change what a user sees, with the reason. They are run and
# listed, but not counted.
EQUIVALENT = {
    "rule 1: duplicate check left to the primary key":
        "the primary key still refuses the second scan, with the same error and message",
}

# (file, original text, mutant text, what the mutant breaks)
MUTANTS = [
    ("sql/sessions/session_pkg.sql", "ELSIF s.session_date <> clock_pkg.today THEN\n      refuse(",
     "ELSIF 1 = 0 THEN\n      refuse(", "rule 3: scan on any date"),
    ("sql/sessions/session_pkg.sql", "ELSIF q.expires_on <= clock_pkg.today THEN",
     "ELSIF q.expires_on < clock_pkg.today THEN", "rule 4: card valid on its expiry day"),
    ("sql/sessions/session_pkg.sql", "sec_pkg.require_role(p_actor_id, 'VILLAGE_LEADER', p_action);",
     "sec_pkg.require_role(p_actor_id, 'VILLAGE_LEADER,AREA_OFFICER', p_action);", "rule 2: officers can scan"),
    ("sql/sessions/session_pkg.sql", "ELSIF r.village_id <> s.village_id THEN",
     "ELSIF 1 = 0 THEN", "rule 2/4: other village's residents accepted"),
    ("sql/sessions/session_pkg.sql", "IF p_used > p_allocated THEN", "IF p_used > p_allocated + 1 THEN",
     "rule 5: one over the allocation slips to the constraint"),
    ("sql/sessions/session_pkg.sql", "IF v_seen > 0 THEN", "IF v_seen > 1 THEN",
     "rule 1: duplicate check left to the primary key"),
    ("sql/reports/report_pkg.sql", "IF v_task = 0 THEN v_out", "IF 1 = 0 THEN v_out",
     "rule 6: report without a task"),
    ("sql/reports/report_pkg.sql", "    ELSIF v = 'SUBMITTED' THEN\n      err_pkg.raise_error",
     "    ELSIF 1 = 0 THEN\n      err_pkg.raise_error", "rule 6: edits allowed under review"),
    ("sql/reports/report_pkg.sql", "IF s.status <> 'CLOSED' THEN\n      err_pkg.raise_error(err_pkg.c_report_incomplete",
     "IF 1 = 0 THEN\n      err_pkg.raise_error(err_pkg.c_report_incomplete", "rule 6: report while open"),
    ("sql/identity/sec_pkg.sql", "IF v_user.is_active <> 'Y' THEN", "IF 1 = 0 THEN",
     "inactive accounts can act"),
    ("sql/identity/sec_pkg.sql", "(p_user.district_id IS NOT NULL AND p_user.district_id = v_district_id)",
     "(p_user.district_id = v_district_id OR p_user.sector_id IS NULL)", "the NULL scope bug, reintroduced"),
    ("sql/identity/identity_pkg.sql", "ELSIF SUBSTR(p_national_id, 2, 4) <> TO_CHAR(p_birth_date, 'YYYY') THEN",
     "ELSIF 1 = 0 THEN", "ID birth year not checked"),
    ("sql/automation/automation.sql", "v_delta NUMBER := CASE WHEN INSERTING THEN 1 ELSE -1 END;",
     "v_delta NUMBER := CASE WHEN INSERTING THEN 1 ELSE 0 END;", "counter not decremented"),
    ("sql/automation/automation.sql", "AND NVL(MAX(CASE WHEN k = 4 THEN came END), 1) = 1) LOOP",
     "AND 1 = 1) LOOP", "absence alert repeated every session"),
    ("sql/history/history.sql", "hist_pkg.diff(d, 'reviewed_by', :old.reviewed_by, :new.reviewed_by);",
     "NULL;", "reviewer not in history"),
    ("sql/console/app_pkg.sql", "IF v_today IS NULL AND v_earlier IS NOT NULL AND v_next IS NOT NULL THEN",
     "IF 1 = 0 THEN", "console guesses which session a late entry belongs to"),
    ("sql/console/app_pkg.sql", "FROM umuganda_session WHERE village_id = u.village_id AND status = 'OPEN';",
     "FROM umuganda_session WHERE village_id = u.village_id AND status = 'OPEN' AND session_date = clock_pkg.today;",
     "session left open overnight cannot be closed"),
    ("sql/console/app_pkg.sql", "WHERE sm.qty_used > 0\n                 AND (v_district IS NULL OR g.district = v_district)",
     "WHERE sm.qty_used > 0\n                 AND (1 = 1)", "officer answers include other districts' materials"),
]


def unit_containing(text: str, needle: str) -> str:
    """The CREATE OR REPLACE ... / block that holds needle."""
    i = text.index(needle)
    start = text.rfind("CREATE OR REPLACE", 0, i)
    end = text.index("\n/\n", i) + 3
    return text[start:end]


def sqlplus(script: str) -> str:
    r = subprocess.run(["docker", "exec", "-i", "umuganda-oracle", "sqlplus", "-s", "-L", CONN],
                       input=script, capture_output=True, text=True)
    return r.stdout + r.stderr


def compile_unit(unit: str) -> None:
    out = sqlplus("SET FEEDBACK ON\n" + unit + "\nSELECT 'INVALID:' || COUNT(*) FROM user_objects WHERE status = 'INVALID';\nEXIT\n")
    for _ in range(2):  # dependants recompile on next use; force it
        sqlplus("BEGIN DBMS_UTILITY.COMPILE_SCHEMA(USER, FALSE); END;\n/\nEXIT\n")
    if "compilation errors" in out:
        raise RuntimeError(out[-800:])


def run_tests() -> str:
    r = subprocess.run(["docker", "exec", "-i", "-w", "/opt/umuganda/tests", "umuganda-oracle", "sqlplus", "-s",
                        "-L", CONN, "@run_tests.sql", "60", "11"], capture_output=True, text=True)
    return r.stdout


killed = 0
for path, old, new, what in MUTANTS:
    file = ROOT / path
    text = file.read_text()
    assert text.count(old) == 1, f"{path}: mutant site not unique: {old[:50]}"
    unit = unit_containing(text, old)
    compile_unit(unit.replace(old, new))
    try:
        out = run_tests()
    finally:
        compile_unit(unit)
    failed = re.findall(r"FAIL (\w+)", out)
    if failed:
        killed += 1
        print(f"killed    {what:55s} by {', '.join(failed)}")
    elif what in EQUIVALENT:
        print(f"equivalent {what}: {EQUIVALENT[what]}")
    else:
        print(f"SURVIVED  {what}")
real = len(MUTANTS) - len(EQUIVALENT)
print(f"{killed}/{real} mutants killed, {len(EQUIVALENT)} equivalent")
sys.exit(0 if killed == real else 1)
