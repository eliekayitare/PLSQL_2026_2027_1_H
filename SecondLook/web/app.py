"""SecondLook phase-one read-only web dashboard.

No login or write endpoints exist yet. Do not deploy to the public internet.
Later phases add authenticated routes that call PL/SQL packages (not direct DML).
"""
import os
from contextlib import contextmanager
from flask import Flask, render_template
import oracledb

app = Flask(__name__)

@contextmanager
def oracle_connection():
    required = ("ORACLE_USER", "ORACLE_PASSWORD", "ORACLE_DSN")
    missing = [name for name in required if not os.getenv(name)]
    if missing:
        raise RuntimeError("Missing Oracle settings: " + ", ".join(missing))
    connection = oracledb.connect(
        user=os.environ["ORACLE_USER"],
        password=os.environ["ORACLE_PASSWORD"],
        dsn=os.environ["ORACLE_DSN"],
    )
    try:
        yield connection
    finally:
        connection.close()


def read_query(cursor, sql):
    cursor.execute(sql)
    return cursor.fetchall()


@app.route("/")
def dashboard():
    model = {"violation_count": 0, "case_count": 0, "types": [], "monthly": [], "connected": False, "warning": None}
    try:
        with oracle_connection() as con:
            cur = con.cursor()
            model["violation_count"] = read_query(cur, "SELECT COUNT(*) FROM sl_violations")[0][0]
            model["case_count"] = read_query(cur, "SELECT COUNT(*) FROM sl_cases")[0][0]
            model["types"] = read_query(cur, """SELECT violation_type_code, violation_count
                    FROM (SELECT violation_type_code, violation_count FROM sl_v_violation_types
                          ORDER BY violation_count DESC, violation_type_code)
                    WHERE ROWNUM <= 7""")
            model["monthly"] = read_query(cur, """SELECT TO_CHAR(month_start, 'YYYY-MM'), violation_count
                    FROM (SELECT month_start, violation_count FROM sl_v_monthly_violations
                          ORDER BY month_start DESC)
                    WHERE ROWNUM <= 12""")
            model["connected"] = True
    except (oracledb.Error, RuntimeError):
        model["warning"] = "Oracle is not connected or the database schema is not installed yet. No sample statistics are shown."
    return render_template("index.html", **model)


if __name__ == "__main__":
    # Local-only. Never enable debug on a public server.
    app.run(host="127.0.0.1", port=5000, debug=False)
