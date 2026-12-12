-- identity: accounts, residents and their QR codes.

CREATE TABLE app_user (
  user_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  username    VARCHAR2(60)  NOT NULL CONSTRAINT app_user_username_uk UNIQUE,
  full_name   VARCHAR2(120) NOT NULL,
  role        VARCHAR2(20)  NOT NULL
              CONSTRAINT app_user_role_ck
              CHECK (role IN ('RESIDENT', 'VILLAGE_LEADER', 'AREA_OFFICER', 'ADMIN')),
  is_active   CHAR(1) DEFAULT 'Y' NOT NULL CONSTRAINT app_user_active_ck CHECK (is_active IN ('Y', 'N')),
  village_id  NUMBER REFERENCES village,
  sector_id   NUMBER REFERENCES sector,
  district_id NUMBER REFERENCES district,
  created_at  TIMESTAMP WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL,
  -- Each role carries exactly the scope it acts on.
  CONSTRAINT app_user_scope_ck CHECK (
       (role IN ('RESIDENT', 'VILLAGE_LEADER')
          AND village_id IS NOT NULL AND sector_id IS NULL AND district_id IS NULL)
    OR (role = 'AREA_OFFICER' AND village_id IS NULL
          AND ((sector_id IS NOT NULL AND district_id IS NULL)
            OR (sector_id IS NULL AND district_id IS NOT NULL)))
    OR (role = 'ADMIN' AND village_id IS NULL AND sector_id IS NULL AND district_id IS NULL))
);
-- One active leader per village.
CREATE UNIQUE INDEX app_user_one_leader_ux ON app_user (
  CASE WHEN role = 'VILLAGE_LEADER' AND is_active = 'Y' THEN village_id END);
CREATE INDEX app_user_village_ix ON app_user (village_id);

CREATE TABLE resident (
  resident_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  national_id   CHAR(16) NOT NULL CONSTRAINT resident_nid_uk UNIQUE,
  full_name     VARCHAR2(120) NOT NULL,
  gender        CHAR(1) NOT NULL CONSTRAINT resident_gender_ck CHECK (gender IN ('M', 'F')),
  birth_date    DATE NOT NULL,
  village_id    NUMBER NOT NULL REFERENCES village,
  user_id       NUMBER CONSTRAINT resident_user_uk UNIQUE REFERENCES app_user,
  registered_on DATE NOT NULL,
  is_active     CHAR(1) DEFAULT 'Y' NOT NULL CONSTRAINT resident_active_ck CHECK (is_active IN ('Y', 'N')),
  CONSTRAINT resident_nid_ck CHECK (REGEXP_LIKE(national_id, '^1[0-9]{15}$')),
  CONSTRAINT resident_dates_ck CHECK (birth_date < registered_on)
);
CREATE INDEX resident_village_ix ON resident (village_id);

CREATE TABLE qr_code (
  qr_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  resident_id NUMBER NOT NULL REFERENCES resident,
  token       VARCHAR2(64) NOT NULL CONSTRAINT qr_token_uk UNIQUE,
  issued_on   DATE NOT NULL,
  expires_on  DATE NOT NULL,
  status      VARCHAR2(10) DEFAULT 'ACTIVE' NOT NULL
              CONSTRAINT qr_status_ck CHECK (status IN ('ACTIVE', 'REVOKED')),
  CONSTRAINT qr_dates_ck CHECK (expires_on > issued_on)
);
-- A resident holds at most one active code.
CREATE UNIQUE INDEX qr_one_active_ux ON qr_code (CASE WHEN status = 'ACTIVE' THEN resident_id END);
CREATE INDEX qr_resident_ix ON qr_code (resident_id);
