-- core: audit trail and settings shared by every module.

CREATE TABLE audit_log (
  audit_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  logged_at  TIMESTAMP WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL,
  actor_id   NUMBER,
  action     VARCHAR2(40) NOT NULL,
  entity_key VARCHAR2(100),
  outcome    VARCHAR2(10) NOT NULL CONSTRAINT audit_outcome_ck CHECK (outcome IN ('OK', 'DENIED')),
  message    VARCHAR2(400)
);
CREATE INDEX audit_actor_ix ON audit_log (actor_id, logged_at);

CREATE TABLE app_setting (
  name  VARCHAR2(40) PRIMARY KEY,
  value VARCHAR2(200) NOT NULL
);
-- The fixed clock exists for tests and for generating past sessions. Set this
-- to N in production so attendance can only follow the real date.
INSERT INTO app_setting VALUES ('ALLOW_CLOCK_OVERRIDE', 'Y');
INSERT INTO app_setting VALUES ('QR_VALID_DAYS', '730');
COMMIT;
