
import csv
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
ADMIN_USERNAME = "burera_admin"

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
# DATABASE LOOKUPS
# ===========================================

def get_admin_user(cursor):
    cursor.execute("""
        SELECT user_id
        FROM APP_USERS
        WHERE username = :username
          AND account_status = 'ACTIVE'
    """, username=ADMIN_USERNAME)

    result = cursor.fetchone()

    if not result:
        raise ValueError("Active administrator account not found")

    return result[0]


def get_source_id(cursor, source_type):
    cursor.execute("""
        SELECT source_id
        FROM DATA_SOURCES
        WHERE source_type = :source_type
    """, source_type=source_type)

    result = cursor.fetchone()

    if not result:
        raise ValueError(
            f"Data source not found: {source_type}"
        )

    return result[0]


# ===========================================
# CREATE IMPORT BATCH
# ===========================================

def create_import_batch(cursor, source_id, user_id, filename):
    batch_id_var = cursor.var(oracledb.NUMBER)

    cursor.execute("""
        INSERT INTO IMPORT_BATCHES (
            source_id,
            initiated_by_user_id,
            file_name,
            batch_status,
            started_at
        )
        VALUES (
            :source_id,
            :user_id,
            :filename,
            'PROCESSING',
            SYSTIMESTAMP
        )
        RETURNING batch_id INTO :batch_id
    """, {
        "source_id": source_id,
        "user_id": user_id,
        "filename": filename,
        "batch_id": batch_id_var
    })

    return int(batch_id_var.getvalue()[0])


# ===========================================
# IMPORT CSV RECORDS INTO STAGING
# ===========================================

def import_dataset(connection, user_id, filename, source_type):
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

        source_id = get_source_id(cursor, source_type)

        batch_id = create_import_batch(
            cursor,
            source_id,
            user_id,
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

            cursor.execute("""
                UPDATE IMPORT_BATCHES
                SET batch_status = 'COMPLETED',
                    completed_at = SYSTIMESTAMP
                WHERE batch_id = :batch_id
            """, batch_id=batch_id)

            connection.commit()

            print(
                f"\nCompleted {filename}: "
                f"{imported_count:,} records"
            )
            print(f"Batch ID: {batch_id}\n")

        except Exception:
            connection.rollback()

            cursor.execute("""
                UPDATE IMPORT_BATCHES
                SET batch_status = 'FAILED',
                    completed_at = SYSTIMESTAMP
                WHERE batch_id = :batch_id
            """, batch_id=batch_id)

            connection.commit()
            raise

        finally:
            cursor.close()


# ===========================================
# MAIN
# ===========================================

def main():
    connection = None

    try:
        connection = connect_database()

        cursor = connection.cursor()
        user_id = get_admin_user(cursor)
        cursor.close()

        print("Connected to Oracle successfully.\n")

        for filename, source_type in DATASETS:
            print(f"Starting import: {filename}")

            import_dataset(
                connection,
                user_id,
                filename,
                source_type
            )

        print("All dataset imports completed.")

    except Exception as error:
        print(f"\nIMPORT ERROR: {error}")

    finally:
        if connection:
            connection.close()


if __name__ == "__main__":
    main()
