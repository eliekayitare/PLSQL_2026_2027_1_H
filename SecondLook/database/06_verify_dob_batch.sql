-- Read-only verification for one staged file.
SET VERIFY OFF
ACCEPT first_stage_id NUMBER PROMPT 'First stage ID from the staging command: '
ACCEPT last_stage_id NUMBER PROMPT 'Last stage ID from the staging command: '
ACCEPT expected_rows NUMBER PROMPT 'Source row count from the staging command: '

WITH batch AS (
    SELECT stage_id, processing_status, TRIM(isn_dob_bis_viol) AS source_record_id
    FROM sl_stg_dob_violations
    WHERE stage_id BETWEEN &first_stage_id AND &last_stage_id
), rejection_counts AS (
    SELECT r.stage_id, COUNT(*) AS log_rows
    FROM sl_rejected_records r
    JOIN batch b ON b.stage_id = r.stage_id
    GROUP BY r.stage_id
), totals AS (
    SELECT COUNT(*) AS staged,
           COUNT(CASE WHEN b.processing_status = 'LOADED' THEN 1 END) AS loaded,
           COUNT(CASE WHEN b.processing_status = 'REJECTED' THEN 1 END) AS rejected,
           COUNT(CASE WHEN b.processing_status = 'NEW' THEN 1 END) AS pending,
           COUNT(CASE WHEN b.processing_status = 'LOADED'
                           AND v.violation_id IS NOT NULL THEN 1 END) AS loaded_with_target,
           COUNT(DISTINCT CASE WHEN b.processing_status = 'LOADED'
                               THEN v.violation_id END) AS distinct_loaded_targets,
           COUNT(CASE WHEN b.processing_status = 'REJECTED'
                           AND r.log_rows = 1 THEN 1 END) AS rejected_with_one_log,
           COUNT(CASE WHEN b.processing_status <> 'REJECTED'
                           AND r.log_rows > 0 THEN 1 END) AS unexpected_rejection_logs
    FROM batch b
    LEFT JOIN sl_violations v ON v.source_record_id = b.source_record_id
                             AND v.source_system = 'NYC_DOB_BIS'
    LEFT JOIN rejection_counts r ON r.stage_id = b.stage_id
)
SELECT totals.*, &expected_rows AS expected_source_rows,
       staged - loaded - rejected - pending AS unaccounted_rows,
       CASE WHEN staged > 0 AND staged = &expected_rows
                  AND staged = loaded + rejected AND pending = 0
                  AND loaded = loaded_with_target AND loaded = distinct_loaded_targets
                  AND rejected = rejected_with_one_log AND unexpected_rejection_logs = 0
            THEN 'PASS' ELSE 'CHECK' END AS reconciliation
FROM totals;

SELECT r.rejection_reason, COUNT(*) AS log_rows
FROM sl_rejected_records r
WHERE r.stage_id BETWEEN &first_stage_id AND &last_stage_id
GROUP BY r.rejection_reason
ORDER BY log_rows DESC, r.rejection_reason;

UNDEFINE first_stage_id
UNDEFINE last_stage_id
UNDEFINE expected_rows
