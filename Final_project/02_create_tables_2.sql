/* Task 2: Create the invoice, return, refund and system tables.
   I now add the tables that record what happens in the business.
   invoices and invoice_lines hold the sales, returns link to an
   invoice line so I can later check that a return never exceeds what
   was bought, and refunds link to a return and record who approved
   it. audit_log, alerts and rejected_rows support my history,
   warnings and data cleaning. CHECK constraints block bad values such
   as a zero quantity or an unknown status. */

CREATE TABLE invoices (
  invoice_no    VARCHAR2(20),
  customer_id   NUMBER(10) NOT NULL,
  invoice_date  DATE NOT NULL,
  status        VARCHAR2(10) DEFAULT 'ACTIVE' NOT NULL,
  total_amount  NUMBER(12,2) DEFAULT 0 NOT NULL,
  CONSTRAINT pk_invoices PRIMARY KEY (invoice_no),
  CONSTRAINT fk_invoices_customer FOREIGN KEY (customer_id) REFERENCES customers (customer_id),
  CONSTRAINT ck_invoices_status CHECK (status IN ('ACTIVE','CANCELLED')),
  CONSTRAINT ck_invoices_total CHECK (total_amount >= 0)
);

CREATE TABLE invoice_lines (
  line_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  invoice_no  VARCHAR2(20) NOT NULL,
  stock_code  VARCHAR2(30) NOT NULL,
  quantity    NUMBER(10) NOT NULL,
  unit_price  NUMBER(10,2) NOT NULL,
  CONSTRAINT pk_invoice_lines PRIMARY KEY (line_id),
  CONSTRAINT fk_lines_invoice FOREIGN KEY (invoice_no) REFERENCES invoices (invoice_no),
  CONSTRAINT fk_lines_product FOREIGN KEY (stock_code) REFERENCES products (stock_code),
  CONSTRAINT ck_lines_qty CHECK (quantity > 0),
  CONSTRAINT ck_lines_price CHECK (unit_price > 0)
);

CREATE TABLE returns (
  return_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  line_id       NUMBER NOT NULL,
  return_qty    NUMBER(10) NOT NULL,
  reason        VARCHAR2(200),
  status        VARCHAR2(10) DEFAULT 'REQUESTED' NOT NULL,
  requested_at  DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_returns PRIMARY KEY (return_id),
  CONSTRAINT fk_returns_line FOREIGN KEY (line_id) REFERENCES invoice_lines (line_id),
  CONSTRAINT ck_returns_qty CHECK (return_qty > 0),
  CONSTRAINT ck_returns_status CHECK (status IN ('REQUESTED','APPROVED','REJECTED'))
);

CREATE TABLE refunds (
  refund_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  return_id    NUMBER NOT NULL,
  amount       NUMBER(12,2) NOT NULL,
  approved_by  NUMBER NOT NULL,
  approved_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_refunds PRIMARY KEY (refund_id),
  CONSTRAINT uq_refunds_return UNIQUE (return_id),
  CONSTRAINT fk_refunds_return FOREIGN KEY (return_id) REFERENCES returns (return_id),
  CONSTRAINT fk_refunds_user FOREIGN KEY (approved_by) REFERENCES app_users (user_id),
  CONSTRAINT ck_refunds_amount CHECK (amount > 0)
);

CREATE TABLE audit_log (
  log_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  user_id     NUMBER,
  table_name  VARCHAR2(30) NOT NULL,
  record_id   VARCHAR2(50),
  action      VARCHAR2(30) NOT NULL,
  old_value   VARCHAR2(4000),
  new_value   VARCHAR2(4000),
  changed_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_audit_log PRIMARY KEY (log_id),
  CONSTRAINT fk_audit_user FOREIGN KEY (user_id) REFERENCES app_users (user_id)
);

CREATE TABLE alerts (
  alert_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  alert_type   VARCHAR2(30) NOT NULL,
  message      VARCHAR2(500) NOT NULL,
  created_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  is_resolved  CHAR(1) DEFAULT 'N' NOT NULL,
  CONSTRAINT pk_alerts PRIMARY KEY (alert_id),
  CONSTRAINT ck_alerts_resolved CHECK (is_resolved IN ('Y','N'))
);

CREATE TABLE rejected_rows (
  reject_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  source_row   VARCHAR2(1000),
  reason       VARCHAR2(200) NOT NULL,
  rejected_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_rejected_rows PRIMARY KEY (reject_id)
);
