-- sessions: Umuganda sessions and what is recorded in them.

CREATE TABLE umuganda_session (
  session_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  village_id   NUMBER NOT NULL REFERENCES village,
  session_date DATE NOT NULL,
  attended_count NUMBER DEFAULT 0 NOT NULL,   -- kept by attendance_count_trg
  status       VARCHAR2(10) DEFAULT 'PLANNED' NOT NULL
               CONSTRAINT session_status_ck CHECK (status IN ('PLANNED', 'OPEN', 'CLOSED')),
  created_by   NUMBER NOT NULL REFERENCES app_user,
  opened_by    NUMBER REFERENCES app_user,
  opened_at    TIMESTAMP WITH TIME ZONE,
  closed_at    TIMESTAMP WITH TIME ZONE,
  CONSTRAINT session_uk UNIQUE (village_id, session_date),
  CONSTRAINT session_date_ck CHECK (session_date = TRUNC(session_date)),
  CONSTRAINT session_open_ck CHECK (status = 'PLANNED' OR opened_at IS NOT NULL),
  CONSTRAINT session_closed_ck CHECK ((status = 'CLOSED') = (closed_at IS NOT NULL))
);
CREATE INDEX session_date_ix ON umuganda_session (session_date);

CREATE TABLE attendance (
  session_id  NUMBER NOT NULL REFERENCES umuganda_session,
  resident_id NUMBER NOT NULL REFERENCES resident,
  qr_id       NUMBER NOT NULL REFERENCES qr_code,
  scanned_by  NUMBER NOT NULL REFERENCES app_user,
  scanned_at  TIMESTAMP WITH TIME ZONE NOT NULL,
  -- Rule 1: one scan per resident per session.
  CONSTRAINT attendance_pk PRIMARY KEY (session_id, resident_id)
);
CREATE INDEX attendance_resident_ix ON attendance (resident_id);

CREATE TABLE session_task (
  task_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  session_id  NUMBER NOT NULL REFERENCES umuganda_session,
  category    VARCHAR2(20) NOT NULL CONSTRAINT task_category_ck CHECK (category IN
                ('CLEANING', 'ROAD_REPAIR', 'TREE_PLANTING', 'HOUSE_BUILDING',
                 'TERRACING', 'DRAINAGE', 'CLASSROOM', 'OTHER')),
  description VARCHAR2(200) NOT NULL,
  status      VARCHAR2(10) DEFAULT 'PLANNED' NOT NULL
              CONSTRAINT task_status_ck CHECK (status IN ('PLANNED', 'COMPLETED', 'NOT_DONE')),
  recorded_by NUMBER NOT NULL REFERENCES app_user,
  recorded_at TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX task_session_ix ON session_task (session_id);

CREATE TABLE material (
  material_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name        VARCHAR2(60) NOT NULL CONSTRAINT material_name_uk UNIQUE,
  unit        VARCHAR2(20) NOT NULL
);

CREATE TABLE session_material (
  session_id    NUMBER NOT NULL REFERENCES umuganda_session,
  material_id   NUMBER NOT NULL REFERENCES material,
  qty_requested NUMBER(10,2) DEFAULT 0 NOT NULL,
  qty_allocated NUMBER(10,2) DEFAULT 0 NOT NULL,
  qty_used      NUMBER(10,2) DEFAULT 0 NOT NULL,
  CONSTRAINT session_material_pk PRIMARY KEY (session_id, material_id),
  CONSTRAINT session_material_nonneg_ck CHECK (qty_requested >= 0 AND qty_allocated >= 0 AND qty_used >= 0),
  -- Rule 5: never use more than was allocated.
  CONSTRAINT session_material_alloc_ck CHECK (qty_used <= qty_allocated)
);

CREATE TABLE challenge_type (
  code  VARCHAR2(20) PRIMARY KEY,
  label VARCHAR2(80) NOT NULL
);

CREATE TABLE session_challenge (
  challenge_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  session_id     NUMBER NOT NULL REFERENCES umuganda_session,
  challenge_code VARCHAR2(20) NOT NULL REFERENCES challenge_type,
  description    VARCHAR2(300),
  recorded_by    NUMBER NOT NULL REFERENCES app_user,
  recorded_at    TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX challenge_session_ix ON session_challenge (session_id);

