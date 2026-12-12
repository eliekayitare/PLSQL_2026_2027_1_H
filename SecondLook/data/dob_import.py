"""Inspect and stage the official NYC DOB Violations CSV or ZIP."""
import argparse
from collections import Counter
from contextlib import contextmanager
import csv
import hashlib
import io
import os
from pathlib import Path
import re
import sys
from urllib.parse import urlencode
from urllib.request import urlopen
from zipfile import BadZipFile, ZipFile

ENDPOINT = "https://data.cityofnewyork.us/resource/3h2n-5cm9.csv"
COLUMNS = (
    "isn_dob_bis_viol", "bin", "boro", "block", "lot", "house_number",
    "street", "issue_date", "violation_type_code", "violation_number",
    "description", "disposition_date", "disposition_comments", "violation_category",
)
SETTINGS = ("ORACLE_USER", "ORACLE_PASSWORD", "ORACLE_DSN")


@contextmanager
def open_local_csv(path):
    if path.suffix.lower() == ".zip":
        with ZipFile(path) as archive:
            members = [
                member for member in archive.infolist()
                if not member.is_dir()
                and member.filename.rsplit("/", 1)[-1].casefold() == "dob_violations.csv"
            ]
            if len(members) != 1:
                raise ValueError("Expected exactly one DOB_Violations.csv inside the ZIP.")
            with archive.open(members[0]) as source:
                with io.TextIOWrapper(source, encoding="utf-8-sig", newline="") as stream:
                    yield stream
    else:
        with path.open(encoding="utf-8-sig", newline="") as stream:
            yield stream


def read_csv(stream, limit=None):
    reader = csv.reader(stream, strict=True)
    header = next(reader, [])
    names = [name.strip().lower() for name in header]
    if len(set(names)) != len(names):
        raise ValueError("CSV has duplicate column names.")
    missing = set(COLUMNS) - set(names)
    if missing:
        raise ValueError("Missing CSV fields: " + ", ".join(sorted(missing)))
    positions = [names.index(name) for name in COLUMNS]
    rows = []
    for row in reader:
        if len(row) != len(header):
            raise ValueError(f"CSV row ending at line {reader.line_num} has the wrong field count.")
        rows.append(tuple(row[index] for index in positions))
        if limit is not None and len(rows) == limit:
            break
    if not rows:
        raise ValueError("CSV contains no source rows.")
    return header, rows


def describe(header, rows):
    print("CSV header:", ", ".join(header))
    print("Source rows:", len(rows))
    ids = [row[0] for row in rows]
    print("Nonblank source IDs:", sum(bool(value.strip()) for value in ids))
    print("Distinct nonblank source IDs:", len({value for value in ids if value.strip()}))
    for column in ("issue_date", "disposition_date"):
        index = COLUMNS.index(column)
        shapes = Counter(re.sub(r"[0-9]", "9", row[index].strip()) or "blank" for row in rows)
        print(f"{column} format counts:", dict(shapes.most_common(10)))
    description = COLUMNS.index("description")
    print("Missing descriptions:", sum(not row[description].strip() for row in rows))
    category = COLUMNS.index("violation_category")
    print("Violation categories:", dict(Counter(row[category].strip() for row in rows)))


def stage(rows):
    missing = [name for name in SETTINGS if not os.getenv(name)]
    if missing:
        raise ValueError("Missing Oracle settings: " + ", ".join(missing))
    import oracledb

    binds = ", ".join(f":{index}" for index in range(1, len(COLUMNS) + 1))
    statement = f"INSERT INTO sl_stg_dob_violations ({', '.join(COLUMNS)}) VALUES ({binds})"
    try:
        with oracledb.connect(
            user=os.environ["ORACLE_USER"],
            password=os.environ["ORACLE_PASSWORD"],
            dsn=os.environ["ORACLE_DSN"],
        ) as connection, connection.cursor() as cursor:
            cursor.execute("LOCK TABLE sl_stg_dob_violations IN EXCLUSIVE MODE NOWAIT")
            cursor.execute("SELECT NVL(MAX(stage_id), 0) FROM sl_stg_dob_violations")
            previous_max = cursor.fetchone()[0]
            for start in range(0, len(rows), 500):
                cursor.executemany(statement, rows[start:start + 500])
            cursor.execute(
                """SELECT MIN(stage_id), MAX(stage_id), COUNT(*)
                   FROM sl_stg_dob_violations WHERE stage_id > :previous_max""",
                previous_max=previous_max,
            )
            first, last, count = cursor.fetchone()
            if count != len(rows):
                raise ValueError("Could not isolate the new stage ID range. Staging was rolled back.")
            connection.commit()
    except oracledb.Error as error:
        detail = error.args[0]
        code = getattr(detail, "full_code", "unknown")
        raise ValueError(f"Oracle staging failed ({code}). Check connection, table access, and column sizes.") from None
    print(f"Staged {count} rows. Use stage IDs {first} through {last} in SQL Developer.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("download", "inspect", "stage"))
    parser.add_argument("csv_file", type=Path)
    parser.add_argument("--limit", type=int, default=25000, help="Number of source rows (default: 25000)")
    args = parser.parse_args()

    try:
        if args.limit < 1:
            raise ValueError("Row limit must be positive.")
        if args.action == "download":
            if not 20000 <= args.limit <= 30000:
                raise ValueError("Download limit must be between 20000 and 30000.")
            query = urlencode({"$limit": args.limit, "$order": "isn_dob_bis_viol DESC, :id ASC"})
            url = f"{ENDPOINT}?{query}"
            print("Source URL:", url)
            with urlopen(url, timeout=120) as response:
                payload = response.read()
            header, rows = read_csv(io.StringIO(payload.decode("utf-8-sig"), newline=""))
            print("SHA-256:", hashlib.sha256(payload).hexdigest())
        else:
            print("Local source:", args.csv_file)
            with open_local_csv(args.csv_file) as stream:
                header, rows = read_csv(stream, args.limit)

        describe(header, rows)
        if args.action == "download":
            if len(rows) != args.limit:
                raise ValueError(f"Expected {args.limit} source rows. No file was saved.")
            with args.csv_file.open("xb") as output:
                output.write(payload)
        elif args.action == "stage":
            stage(rows)
    except (OSError, ValueError, csv.Error, ImportError, BadZipFile) as error:
        print(f"DOB import: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
