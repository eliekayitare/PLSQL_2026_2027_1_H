
import csv
import getpass
import os
from pathlib import Path

import oracledb
from dotenv import load_dotenv


# ===========================================
# CONFIGURATION
# ===========================================

PROJECT_DIR = Path(__file__).resolve().parents[1]
DATA_DIR = PROJECT_DIR / "data"

load_dotenv(PROJECT_DIR / ".env")

DB_USER = os.getenv("ORACLE_USER")
DB_PASSWORD = os.getenv("ORACLE_PASSWORD")
DB_DSN = os.getenv("ORACLE_DSN")

BATCH_SIZE = 5000

DATASETS = [
    ("historical.csv", "HISTORICAL"),
    ("observer.csv", "OBSERVERS"),
    ("telemetry.csv", "TELEMETRY"),
]


# ===========================================
# DATABASE CONNECTION
# ===========================================

def connect_database():
    if not all([DB_USER, DB_PASSWORD, DB_DSN]):
        raise ValueError("Missing Oracle credentials in .env")

    return oracledb.connect(
        user=DB_USER,
        password=DB_PASSWORD,
        dsn=DB_DSN
    )


# ===========================================
# APPLICATION SESSION
# ===========================================

def login_application_user(cursor):
    username = os.getenv("APP_USERNAME") or input("Application username: ").strip()
    password = getpass.getpass("Application password: ")

    return cursor.callfunc(
        "PKG_SECURITY.LOGIN",
        oracledb.NUMBER,
        [username, password]
    )


# ===========================================
# CREATE IMPORT BATCH
# ===========================================

def create_import_batch(cursor, source_type, filename):
    batch_id_var = cursor.var(oracledb.NUMBER)

    cursor.callproc(
        "PKG_DATA_VALIDATION.CREATE_BATCH",
        [source_type, filename, batch_id_var]
    )

    return int(batch_id_var.getvalue())


# ===========================================
# IMPORT CSV RECORDS INTO STAGING
# ===========================================

def import_dataset(connection, filename, source_type):
    file_path = DATA_DIR / filename

    if not file_path.exists():
        raise FileNotFoundError(f"File not found: {file_path}")

    with file_path.open(
        "r",
        encoding="utf-8-sig",
        newline=""
    ) as csv_file:

        reader = csv.DictReader(csv_file)

        if reader.fieldnames != ["Timestamp", "Value"]:
            raise ValueError(
                f"Unexpected CSV headers in {filename}: "
                f"{reader.fieldnames}"
            )

        cursor = connection.cursor()

        batch_id = create_import_batch(
            cursor,
            source_type,
            filename
        )

        connection.commit()

        insert_sql = """
            INSERT INTO STAGING_WATER_LEVELS (
                batch_id,
                source_row_number,
                station_code,
                observed_at_raw,
                water_level_raw
            )
            VALUES (
                :batch_id,
                :row_number,
                :station_code,
                :timestamp,
                :water_level
            )
        """

        rows = []
        imported_count = 0

        try:
            for row_number, record in enumerate(reader, start=2):

                rows.append({
                    "batch_id": batch_id,
                    "row_number": row_number,
                    "station_code": "294702",
                    "timestamp": record["Timestamp"],
                    "water_level": record["Value"]
                })

                if len(rows) >= BATCH_SIZE:
                    cursor.executemany(insert_sql, rows)
                    connection.commit()

                    imported_count += len(rows)
                    print(
                        f"{filename}: {imported_count:,} rows imported"
                    )

                    rows.clear()

            if rows:
                cursor.executemany(insert_sql, rows)
                connection.commit()

                imported_count += len(rows)

            cursor.callproc(
                "PKG_DATA_VALIDATION.COMPLETE_BATCH",
                [batch_id]
            )

            connection.commit()

            print(
                f"\nCompleted {filename}: "
                f"{imported_count:,} records"
            )
            print(f"Batch ID: {batch_id}\n")

        except Exception as import_error:
            connection.rollback()

            try:
                cursor.callproc(
                    "PKG_DATA_VALIDATION.FAIL_BATCH",
                    [batch_id]
                )
                connection.commit()
            except Exception as status_error:
                connection.rollback()
                raise RuntimeError(
                    f"Import failed ({import_error}); could not mark batch "
                    f"{batch_id} as FAILED ({status_error})."
                ) from import_error

            raise

        finally:
            cursor.close()

    return batch_id


# ===========================================
# MAIN
# ===========================================

def main():
    connection = None

    try:
        connection = connect_database()

        cursor = connection.cursor()
        login_application_user(cursor)
        connection.commit()
        cursor.close()

        print("Connected to Oracle successfully.\n")

        batch_ids = {}
        for filename, source_type in DATASETS:
            print(f"Starting import: {filename}")

            batch_ids[source_type] = import_dataset(
                connection,
                filename,
                source_type
            )

        cursor = connection.cursor()
        try:
            cursor.callproc(
                "PKG_MONITORING.CONFIGURE_THRESHOLDS_FROM_BATCH",
                [batch_ids["TELEMETRY"]]
            )
            cursor.callproc("PKG_DATA_VALIDATION.PROCESS_ALL_BATCHES")
            connection.commit()
        finally:
            cursor.close()

        print("All dataset imports and validations completed.")

    except Exception as error:
        print(f"\nIMPORT ERROR: {error}")
        raise

    finally:
        if connection:
            connection.close()


if __name__ == "__main__":
    main()
