/* Task 1: Create the lookup and user tables.
   I start with the tables that other tables depend on. roles and
   app_users hold who can use the system and what each person may do,
   countries and customers hold who buys, and products holds what is
   sold. Each table has a primary key so every row is unique, foreign
   keys link the tables together, and CHECK constraints stop invalid
   values such as an unknown status. */

CREATE TABLE roles (
  role_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  role_name  VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_roles PRIMARY KEY (role_id),
  CONSTRAINT uq_roles_name UNIQUE (role_name)
);

CREATE TABLE app_users (
  user_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  username   VARCHAR2(50) NOT NULL,
  role_id    NUMBER NOT NULL,
  is_active  CHAR(1) DEFAULT 'Y' NOT NULL,
  CONSTRAINT pk_app_users PRIMARY KEY (user_id),
  CONSTRAINT uq_app_users_username UNIQUE (username),
  CONSTRAINT fk_users_role FOREIGN KEY (role_id) REFERENCES roles (role_id),
  CONSTRAINT ck_users_active CHECK (is_active IN ('Y','N'))
);

CREATE TABLE countries (
  country_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  country_name  VARCHAR2(60) NOT NULL,
  CONSTRAINT pk_countries PRIMARY KEY (country_id),
  CONSTRAINT uq_countries_name UNIQUE (country_name)
);

CREATE TABLE customers (
  customer_id  NUMBER(10),
  country_id   NUMBER NOT NULL,
  status       VARCHAR2(10) DEFAULT 'ACTIVE' NOT NULL,
  CONSTRAINT pk_customers PRIMARY KEY (customer_id),
  CONSTRAINT fk_customers_country FOREIGN KEY (country_id) REFERENCES countries (country_id),
  CONSTRAINT ck_customers_status CHECK (status IN ('ACTIVE','ARCHIVED'))
);

CREATE TABLE products (
  stock_code   VARCHAR2(30),
  description  VARCHAR2(500),
  CONSTRAINT pk_products PRIMARY KEY (stock_code)
)