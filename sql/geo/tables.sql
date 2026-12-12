-- geo: administrative divisions loaded from knowbee/rwanda.

CREATE TABLE province (
  province_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name        VARCHAR2(40) NOT NULL CONSTRAINT province_name_uk UNIQUE
);

CREATE TABLE district (
  district_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  province_id NUMBER NOT NULL REFERENCES province,
  name        VARCHAR2(60) NOT NULL CONSTRAINT district_name_uk UNIQUE
);

CREATE TABLE sector (
  sector_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  district_id NUMBER NOT NULL REFERENCES district,
  name        VARCHAR2(60) NOT NULL,
  CONSTRAINT sector_uk UNIQUE (district_id, name)
);

CREATE TABLE cell (
  cell_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  sector_id NUMBER NOT NULL REFERENCES sector,
  name      VARCHAR2(60) NOT NULL,
  CONSTRAINT cell_uk UNIQUE (sector_id, name)
);

CREATE TABLE village (
  village_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  cell_id         NUMBER NOT NULL REFERENCES cell,
  name            VARCHAR2(80) NOT NULL,
  latitude        NUMBER(9,6),
  longitude       NUMBER(9,6),
  location_source VARCHAR2(40),
  CONSTRAINT village_uk UNIQUE (cell_id, name),
  -- Rwanda's bounding box: a matched point outside it is a bad match.
  CONSTRAINT village_lat_ck CHECK (latitude  IS NULL OR latitude  BETWEEN -2.9 AND -1.0),
  CONSTRAINT village_lon_ck CHECK (longitude IS NULL OR longitude BETWEEN 28.8 AND 31.0),
  CONSTRAINT village_loc_ck CHECK ((latitude IS NULL) = (longitude IS NULL))
);
CREATE INDEX village_cell_ix ON village (cell_id);
