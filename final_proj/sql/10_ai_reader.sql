

-- AI Reader
CREATE USER ai_reader IDENTIFIED BY "Reader2026";
GRANT CREATE SESSION TO ai_reader;

BEGIN
    FOR v IN (SELECT view_name FROM user_views
              WHERE  view_name LIKE 'V\_AI\_%' ESCAPE '\') LOOP
        EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.view_name || ' TO ai_reader';
        DBMS_OUTPUT.PUT_LINE('Granted SELECT on ' || v.view_name);
    END LOOP;
END;
/
