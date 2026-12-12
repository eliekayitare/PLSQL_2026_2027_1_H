#!/usr/bin/env bash
# One entry point:  ./run.sh up | install | load | test | generate | check | all | sql
set -euo pipefail
cd "$(dirname "$0")"
SYS_PW=${ORACLE_PASSWORD:-umuganda_sys}
APP_PW=${UMUGANDA_PASSWORD:-umuganda_app}
ADMIN=${UMUGANDA_ADMIN:-admin}
C=umuganda-oracle
CONN="umuganda/${APP_PW}@//localhost/FREEPDB1"

sql_app() { docker exec -i -w "$1" "$C" sqlplus -s -L "$CONN" "${@:2}"; }

case "${1:-all}" in
  up)
    docker compose up -d
    until [ "$(docker inspect -f '{{.State.Health.Status}}' $C)" = healthy ]; do sleep 3; done
    echo "oracle ready" ;;
  install)
    docker exec -i -w /opt/umuganda/sql/core "$C" sqlplus -s -L / as sysdba @sys_setup.sql "$APP_PW" "${AI_PW:-umuganda_ai_ro}"
    sql_app /opt/umuganda/sql @install.sql "$ADMIN" ;;
  load)
    sql_app /opt/umuganda/sql <<'SQL'
WHENEVER SQLERROR EXIT FAILURE
SET SERVEROUTPUT ON SIZE UNLIMITED FEEDBACK OFF
EXEC geo_pkg.load_all
EXEC geo_pkg.print_load_report
DECLARE n NUMBER; BEGIN n := inv_pkg.check_all('geo'); IF n > 0 THEN raise_application_error(-20000, n || ' geo invariant(s) broken'); END IF; END;
/
EXIT
SQL
    ;;
  test)
    sql_app /opt/umuganda/tests @run_tests.sql "${WALK_STEPS:-400}" "${SEED:-7}" ;;
  generate)
    sql_app /opt/umuganda/sql <<SQL
WHENEVER SQLERROR EXIT FAILURE
SET SERVEROUTPUT ON SIZE UNLIMITED FEEDBACK OFF
EXEC gen_pkg.run('${ADMIN}', p_months => ${MONTHS:-12}, p_villages_per_sector => ${PER_SECTOR:-1}, p_seed => ${SEED:-42})
DECLARE v_admin NUMBER; n NUMBER;
BEGIN
  SELECT user_id INTO v_admin FROM app_user WHERE username = '${ADMIN}';
  n := forecast_pkg.refresh(v_admin);
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('  forecast ready, ' || n || ' district(s) flagged');
END;
/
EXIT
SQL
    ;;
  check)
    sql_app /opt/umuganda/sql <<'SQL'
WHENEVER SQLERROR EXIT FAILURE
SET SERVEROUTPUT ON SIZE UNLIMITED FEEDBACK OFF
DECLARE n NUMBER; BEGIN n := inv_pkg.check_all; IF n > 0 THEN raise_application_error(-20000, n || ' invariant(s) broken'); END IF; DBMS_OUTPUT.PUT_LINE('all invariants hold'); END;
/
EXIT
SQL
    ;;
  sql) docker exec -it "$C" sqlplus -L "$CONN" ;;
  all) ./run.sh up; ./run.sh install; ./run.sh load; ./run.sh test; ./run.sh generate; ./run.sh check ;;
  *) echo "usage: $0 up|install|load|test|generate|check|all|sql"; exit 2 ;;
esac
