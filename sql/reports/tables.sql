-- reports: session reports and their review.

CREATE TABLE session_report (
  session_id   NUMBER PRIMARY KEY REFERENCES umuganda_session,
  status       VARCHAR2(10) NOT NULL
               CONSTRAINT report_status_ck CHECK (status IN ('SUBMITTED', 'APPROVED', 'REJECTED')),
  summary      VARCHAR2(1000),
  submitted_by NUMBER NOT NULL REFERENCES app_user,
  submitted_at TIMESTAMP WITH TIME ZONE NOT NULL,
  reviewed_by  NUMBER REFERENCES app_user,
  reviewed_at  TIMESTAMP WITH TIME ZONE,
  review_note  VARCHAR2(500),
  CONSTRAINT report_review_ck CHECK (status = 'SUBMITTED' OR (reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL))
);
