-- Narrow read-only authentication surface for the AI database account.
-- The AI reader must never receive EXECUTE on CYBER_SECURITY_PKG, whose other
-- procedures can administer users. This wrapper exposes session authentication
-- and role checking only, both backed by SELECT-only checks.
CREATE OR REPLACE PACKAGE cyber_ai_auth_pkg AUTHID DEFINER AS
  PROCEDURE login_read_only(p_username VARCHAR2,p_password VARCHAR2);
  PROCEDURE require_any_role(p_role_1 VARCHAR2,p_role_2 VARCHAR2 DEFAULT NULL,
                             p_role_3 VARCHAR2 DEFAULT NULL,p_role_4 VARCHAR2 DEFAULT NULL,
                             p_role_5 VARCHAR2 DEFAULT NULL);
END cyber_ai_auth_pkg;
/

CREATE OR REPLACE PACKAGE BODY cyber_ai_auth_pkg AS
  PROCEDURE login_read_only(p_username VARCHAR2,p_password VARCHAR2) IS
  BEGIN
    cyber_security_pkg.login_read_only(p_username,p_password);
  END;

  PROCEDURE require_any_role(p_role_1 VARCHAR2,p_role_2 VARCHAR2 DEFAULT NULL,
                             p_role_3 VARCHAR2 DEFAULT NULL,p_role_4 VARCHAR2 DEFAULT NULL,
                             p_role_5 VARCHAR2 DEFAULT NULL) IS
  BEGIN
    cyber_security_pkg.require_any_role(p_role_1,p_role_2,p_role_3,p_role_4,p_role_5);
  END;
END cyber_ai_auth_pkg;
/
