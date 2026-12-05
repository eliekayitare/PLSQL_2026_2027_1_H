

CREATE TABLE roles (
  role_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  role_name VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_roles PRIMARY KEY (role_id),
  CONSTRAINT uq_roles_name UNIQUE (role_name)
);

CREATE TABLE agencies (
  agency_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  agency_name VARCHAR2(200) NOT NULL,
  CONSTRAINT pk_agencies PRIMARY KEY (agency_id),
  CONSTRAINT uq_agencies_name UNIQUE (agency_name)
);

CREATE TABLE service_types (
  service_type_id NUMBER GENERATED ALWAYS AS IDENTITY,
  service_name    VARCHAR2(200) NOT NULL,
  service_code    VARCHAR2(30),
  target_days     NUMBER(4),
  CONSTRAINT pk_service_types PRIMARY KEY (service_type_id),
  CONSTRAINT uq_service_types_name UNIQUE (service_name),
  CONSTRAINT ck_service_types_days CHECK (target_days IS NULL OR target_days > 0)
);

CREATE TABLE request_statuses (
  status_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  status_name VARCHAR2(20) NOT NULL,
  CONSTRAINT pk_request_statuses PRIMARY KEY (status_id),
  CONSTRAINT uq_request_statuses_name UNIQUE (status_name),
  CONSTRAINT ck_request_statuses_name CHECK (status_name IN ('Open','Closed'))
);

CREATE TABLE areas (
  area_id NUMBER GENERATED ALWAYS AS IDENTITY,
  zipcode VARCHAR2(10) NOT NULL,
  CONSTRAINT pk_areas PRIMARY KEY (area_id),
  CONSTRAINT uq_areas_zip UNIQUE (zipcode)
);

INSERT INTO roles (role_name) VALUES ('ADMIN');
INSERT INTO roles (role_name) VALUES ('AGENCY_OFFICER');
INSERT INTO roles (role_name) VALUES ('ANALYST');
INSERT INTO request_statuses (status_name) VALUES ('Open');
INSERT INTO request_statuses (status_name) VALUES ('Closed');
COMMIT;

