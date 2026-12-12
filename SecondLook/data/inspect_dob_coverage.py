"""Print issue-date coverage from a local DOB ZIP or CSV without loading Oracle."""

import argparse
from collections import Counter
import csv
from datetime import date
from pathlib import Path

from dob_import import open_local_csv


def coverage(stream):
    rows = csv.reader(stream)
    header = next(rows)
    issue_index = [column.strip().upper() for column in header].index("ISSUE_DATE")
    months = Counter()
    rejected = Counter()
    first = last = None
    total = 0
    for total, row in enumerate(rows, start=1):
        value = row[issue_index].strip() if issue_index < len(row) else ""
        if not value:
            rejected["missing"] += 1
            continue
        if len(value) != 8 or not value.isascii() or not value.isdecimal():
            rejected["invalid format"] += 1
            continue
        try:
            issued = date(int(value[:4]), int(value[4:6]), int(value[6:]))
        except ValueError:
            rejected["invalid calendar date"] += 1
            continue
        months[issued.year, issued.month] += 1
        first = issued if first is None else min(first, issued)
        last = issued if last is None else max(last, issued)
    return total, rejected, first, last, months


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    args = parser.parse_args()
    with open_local_csv(args.source) as stream:
        total, rejected, first, last, months = coverage(stream)
    print(f"Rows: {total:,}. Observed months: {len(months):,}. Issue dates: {first} to {last}.")
    print(f"Excluded issue dates: {dict(rejected)}")
    print("month,source_rows")
    for (year, month), count in sorted(months.items()):
        print(f"{year:04d}-{month:02d},{count}")


if __name__ == "__main__":
    main()
