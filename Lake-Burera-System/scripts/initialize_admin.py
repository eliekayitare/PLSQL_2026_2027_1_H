import getpass
import os
from pathlib import Path

import oracledb
from dotenv import load_dotenv


PROJECT_DIR = Path(__file__).resolve().parents[1]
load_dotenv(PROJECT_DIR / ".env")

DB_USER = os.getenv("ORACLE_USER")
DB_PASSWORD = os.getenv("ORACLE_PASSWORD")
DB_DSN = os.getenv("ORACLE_DSN")
ADMIN_USERNAME = "burera_admin"


def main():
    if not all([DB_USER, DB_PASSWORD, DB_DSN]):
        raise ValueError("Missing Oracle connection settings in Lake-Burera-System/.env")

    password = getpass.getpass("Choose the initial application admin password: ")
    confirmation = getpass.getpass("Confirm the password: ")

    if password != confirmation:
        raise ValueError("The password entries do not match.")

    if len(password) < 12:
        raise ValueError("The admin password must contain at least 12 characters.")

    connection = None
    cursor = None

    try:
        connection = oracledb.connect(
            user=DB_USER,
            password=DB_PASSWORD,
            dsn=DB_DSN
        )
        cursor = connection.cursor()
        cursor.callproc("PKG_SECURITY.INITIALIZE_ADMIN", [password])

        cursor.callfunc(
            "PKG_SECURITY.LOGIN",
            oracledb.NUMBER,
            [ADMIN_USERNAME, password]
        )
        cursor.callproc("PKG_SECURITY.LOGOUT")
        connection.commit()

        print(
            "Initial admin account configured and verified. "
            "Sign in as burera_admin when using the project."
        )
    except Exception:
        if connection:
            connection.rollback()
        raise
    finally:
        if cursor:
            cursor.close()
        if connection:
            connection.close()


if __name__ == "__main__":
    main()
