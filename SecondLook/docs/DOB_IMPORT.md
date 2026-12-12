# Phase 2 DOB Violations import

Use the [Data.gov catalog](https://catalog.data.gov/dataset/dob-violations) and [NYC Open Data dataset](https://data.cityofnewyork.us/d/3h2n-5cm9) for source attribution. Use the local `DOB_Violations.zip` or extracted `DOB_Violations.csv`. The loader reads the first 25,000 source rows in file order by default and reads the CSV directly from the ZIP without extracting it. Keep the original archive as the source artifact.

## Source mapping and cleaning

The NYC catalog lists 18 columns. The importer maps these 14 API field names by header, regardless of column order or capitalization. The remaining source columns stay in the downloaded CSV.

| Official API fields | Staging and destination |
| --- | --- |
| `isn_dob_bis_viol` | Raw source ID in staging. Becomes `sl_violations.source_record_id`; kept as text with leading zeros preserved. |
| `bin`, `boro`, `block`, `lot`, `house_number`, `street` | Raw property fields in staging. A usable BIN identifies one property, with borough and address fields from its first accepted row. A matching property is reused. |
| `issue_date`, `disposition_date` | Raw date text in staging. Oracle validates dates using exact `YYYYMMDD` and `YYYY-MM-DD` masks. |
| `violation_category` | Raw source category in staging, used to recognize explicit test or deleted labels. |
| `violation_type_code`, `violation_number`, `description`, `disposition_comments` | Violation fields. Blank or whitespace-only descriptions become NULL in the operational table. Populated descriptions and comments are preserved without truncation. |

The stage loader keeps the original CSV field values, including leading zeros. Oracle stores empty strings as NULL. The package trims surrounding spaces from identifiers, dates, and short codes. For this import, a numeric-text source ID and a valid issue date are required. A blank disposition date stays NULL. Invalid populated dates are rejected. A blank, all-zero, or borough-only BIN such as `1000000` leaves the violation unlinked to a property. Other malformed BINs are rejected. Oversized destination values are rejected rather than truncated. The original staging column capacities still apply. If a field exceeds a staging column's capacity, the entire staging attempt rolls back and the CSV stays available for inspection.

Explicit test or deleted labels in the source category, or whole-field record markers in a description or disposition comment, produce `SOURCE_TEST_RECORD` or `SOURCE_DELETED_RECORD`. Those rows are kept in staging and count as rejected in reconciliation. Dismissed or resolved statuses and ordinary mentions of inspections or tests are retained.

The first valid staged row for a source ID is loaded. A later valid row with that ID receives `DUPLICATE_SOURCE_ID`, including when the ID is already in the destination before the batch starts. The package records one reason per rejected row. Valid violations carry the source system `NYC_DOB_BIS`. This import does not create demonstration cases, owners, or case activity.

## Execution order

1. Use the existing Phase 1 installation. In SQL Developer connect to `SECONDLOOK` on service `orclpdb`. Confirm the connection and Phase 2 tables with these read-only checks.

   ```sql
   SELECT USER, SYS_CONTEXT('USERENV', 'CON_NAME') AS container_name FROM dual;

   SELECT table_name FROM user_tables
   WHERE table_name IN (
       'SL_STG_DOB_VIOLATIONS', 'SL_REJECTED_RECORDS', 'SL_PROPERTIES', 'SL_VIOLATIONS'
   )
   ORDER BY table_name;
   ```

2. From the project root, use a Python environment with the dependencies in `web/requirements.txt`. Inspect the first 25,000 rows. The same command accepts a path to the extracted CSV.

   ```powershell
   python data/dob_import.py inspect data/DOB_Violations.zip --limit 25000
   ```

   The output shows the actual headers, date shapes, missing descriptions and categories for this prefix. Compact `YYYYMMDD` dates are expected. The package also accepts exact `YYYY-MM-DD` when present. Short or malformed nonblank dates are rejected instead of guessed. Blank issue dates are rejected and blank disposition dates remain NULL.

3. In SQL Developer, run `database/04_add_dob_category.sql` with **F5**. Verify that `SL_STG_DOB_VIOLATIONS.VIOLATION_CATEGORY` exists. This adds a nullable staging column and preserves existing rows. Then run `database/04_dob_import_package.sql` with **F5** and confirm that both `PACKAGE` and `PACKAGE BODY` are `VALID`.

4. In a private `.env`, set `ORACLE_USER=SECONDLOOK`, your local `ORACLE_PASSWORD`, and `ORACLE_DSN=localhost:1521/orclpdb` if that is the host and port used in SQL Developer. Stage the same 25,000 source rows you inspected and record the first stage ID, last stage ID, and row count printed.

   ```powershell
   python -m dotenv run -- python data/dob_import.py stage data/DOB_Violations.zip --limit 25000
   ```

   Source ID values are read as text. Explicit exclusions remain part of the staged count so the PL/SQL rejection log and reconciliation can account for them. Staging uses one transaction and an exclusive staging-table lock. If an error occurs, it closes without committing any of the batch. Reuse the reported range to retry processing.

5. In SQL Developer, use a worksheet without unrelated uncommitted work. Run `database/05_process_dob_batch.sql` with **F5**, entering the two stage IDs. The package fetches 500 rows at a time with `BULK COLLECT` and uses `FORALL` for status updates and rejection logging. It processes only `NEW` rows in the requested range. The script commits on success. An unexpected database error rolls back the package's work and leaves its staging rows available for retry.

6. Run `database/06_verify_dob_batch.sql` with **F5**. Enter the same range and original source row count. A completed batch reports **PASS** when the CSV row count matches staging, staged equals loaded plus rejected, no rows are pending, every loaded row has a distinct matching source violation, and every rejected row has exactly one rejection log. Use the second result to explain rejection reasons.

Run step 5 again with the same range to check rerun safety. Step 6 should report the same counts. Staging the same CSV again creates another raw batch, so use the existing range when rerunning. If you intentionally process another copy, existing source IDs are rejected and the destination stays free of duplicate violations. Run one staging or processing operation at a time.

## Verification status

The local archive was inspected. The revised package and end-to-end import must be verified against Oracle by running the steps above.
