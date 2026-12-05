
CREATE TABLE status_history (
  history_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  request_id   NUMBER(12) NOT NULL,
  old_status_id NUMBER,
  new_status_id NUMBER NOT NULL,
  changed_by   NUMBER,
  changed_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_status_history PRIMARY KEY (history_id),
  CONSTRAINT fk_sh_request FOREIGN KEY (request_id)    REFERENCES service_requests(request_id),
  CONSTRAINT fk_sh_old     FOREIGN KEY (old_status_id) REFERENCES request_statuses(status_id),
  CONSTRAINT fk_sh_new     FOREIGN KEY (new_status_id) REFERENCES request_statuses(status_id),
  CONSTRAINT fk_sh_user    FOREIGN KEY (changed_by)    REFERENCES users(user_id)
);

CREATE TABLE audit_log (
  audit_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  app_user_id NUMBER,
  db_user     VARCHAR2(50) DEFAULT USER,
  action      VARCHAR2(30) NOT NULL,
  table_name  VARCHAR2(50) NOT NULL,
  record_id   NUMBER,
  old_value   VARCHAR2(500),
  new_value   VARCHAR2(500),
  changed_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_audit_log PRIMARY KEY (audit_id),
  CONSTRAINT fk_audit_user FOREIGN KEY (app_user_id) REFERENCES users(user_id)
);

CREATE TABLE alerts (
  alert_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  request_id  NUMBER(12) NOT NULL,
  alert_type  VARCHAR2(30) NOT NULL,
  message     VARCHAR2(300) NOT NULL,
  is_resolved CHAR(1) DEFAULT 'N' NOT NULL,
  created_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_alerts PRIMARY KEY (alert_id),
  CONSTRAINT fk_alert_request FOREIGN KEY (request_id) REFERENCES service_requests(request_id),
  CONSTRAINT ck_alert_type CHECK (alert_type IN ('LATE_REQUEST')),
  CONSTRAINT ck_alert_resolved CHECK (is_resolved IN ('Y','N'))
);

CREATE TABLE load_runs (
  load_run_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  started_at    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  finished_at   TIMESTAMP,
  started_by    NUMBER,
  rows_read     NUMBER DEFAULT 0 NOT NULL,
  rows_loaded   NUMBER DEFAULT 0 NOT NULL,
  rows_rejected NUMBER DEFAULT 0 NOT NULL,
  CONSTRAINT pk_load_runs PRIMARY KEY (load_run_id),
  CONSTRAINT fk_lr_user FOREIGN KEY (started_by) REFERENCES users(user_id)
);

CREATE TABLE rejected_records (
  reject_id         NUMBER GENERATED ALWAYS AS IDENTITY,
  load_run_id       NUMBER NOT NULL,
  source_request_id VARCHAR2(50),
  reject_reason     VARCHAR2(50) NOT NULL,
  raw_status        VARCHAR2(50),
  raw_agency        VARCHAR2(500),
  raw_requested     VARCHAR2(50),
  raw_closed        VARCHAR2(50),
  rejected_at       TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_rejected PRIMARY KEY (reject_id),
  CONSTRAINT fk_rej_run FOREIGN KEY (load_run_id) REFERENCES load_runs(load_run_id)
);

CREATE TABLE predictions (
  prediction_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  service_type_id NUMBER NOT NULL,
  agency_id       NUMBER NOT NULL,
  method          VARCHAR2(30) NOT NULL,
  predicted_hours NUMBER(10,2) NOT NULL,
  created_at      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_predictions PRIMARY KEY (prediction_id),
  CONSTRAINT fk_pred_type   FOREIGN KEY (service_type_id) REFERENCES service_types(service_type_id),
  CONSTRAINT fk_pred_agency FOREIGN KEY (agency_id)       REFERENCES agencies(agency_id),
  CONSTRAINT ck_pred_method CHECK (method IN ('MEDIAN','REGRESSION')),
  CONSTRAINT ck_pred_hours  CHECK (predicted_hours >= 0)
);

CREATE TABLE prediction_eval (
  eval_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  method       VARCHAR2(30) NOT NULL,
  test_rows    NUMBER NOT NULL,
  mae_hours    NUMBER(10,2) NOT NULL,
  rmse_hours   NUMBER(10,2) NOT NULL,
  is_selected  CHAR(1) DEFAULT 'N' NOT NULL,
  evaluated_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_pred_eval PRIMARY KEY (eval_id),
  CONSTRAINT ck_eval_method CHECK (method IN ('MEDIAN','REGRESSION')),
  CONSTRAINT ck_eval_selected CHECK (is_selected IN ('Y','N'))
);

SELECT table_name,
       COUNT(CASE WHEN constraint_type='P' THEN 1 END) pk,
       COUNT(CASE WHEN constraint_type='R' THEN 1 END) fk,
       COUNT(CASE WHEN constraint_type='C' THEN 1 END) chk
FROM user_constraints
GROUP BY table_name ORDER BY table_name;