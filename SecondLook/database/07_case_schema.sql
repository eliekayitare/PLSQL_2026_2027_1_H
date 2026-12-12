-- Phase 3 additive migration. Run once in the SECONDLOOK schema.
-- Run in a dedicated worksheet. Oracle commits DDL.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

ALTER TABLE sl_users ADD (
    oracle_username VARCHAR2(128 BYTE),
    CONSTRAINT sl_users_oracle_username_uq UNIQUE (oracle_username)
);

ALTER TABLE sl_cases ADD (
    reporting_inspector_id NUMBER,
    CONSTRAINT sl_case_reporting_insp_fk
        FOREIGN KEY (reporting_inspector_id) REFERENCES sl_users(user_id)
);

ALTER TABLE sl_corrective_actions ADD (reported_at TIMESTAMP);

-- One current assignment per case and assignment type. Ended rows remain as history.
CREATE UNIQUE INDEX sl_assign_one_active_uix ON sl_assignments (
    CASE WHEN ended_at IS NULL THEN case_id END,
    CASE WHEN ended_at IS NULL THEN assignment_type END
);
