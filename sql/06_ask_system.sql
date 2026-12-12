-- Global Earthquake Monitoring and Risk Alert System
-- Student ID: 29815
-- File 06: ask a question in normal words (local Ollama model)
-- The model only decides what the question is about. Every number in the
-- answer comes from a view, so it cannot invent facts or change data.
-- Run as QUAKE, after the network permission has been granted.

CREATE OR REPLACE VIEW v_events AS
SELECT e.event_time, e.magnitude, e.depth_km, e.place, r.region_name
  FROM earthquakes e
  JOIN regions r ON r.region_id = e.region_id
 WHERE e.is_active = 'Y';

CREATE OR REPLACE VIEW v_alerts AS
SELECT a.status, e.event_time, e.magnitude, e.place
  FROM alerts a
  JOIN earthquakes e ON e.quake_id = a.quake_id;

CREATE OR REPLACE VIEW v_forecast AS
SELECT target_month, method, predicted_count FROM predictions;

CREATE OR REPLACE PACKAGE pkg_ai AS
    PROCEDURE ask(p_user VARCHAR2, p_question VARCHAR2);
END pkg_ai;
/

CREATE OR REPLACE PACKAGE BODY pkg_ai AS

    -- Asks the model which kind of question this is
    FUNCTION classify(p_question VARCHAR2) RETURN VARCHAR2 IS
        v_req    UTL_HTTP.REQ;
        v_res    UTL_HTTP.RESP;
        v_body   VARCHAR2(8000);
        v_chunk  VARCHAR2(8000);
        v_reply  CLOB;
        v_json   JSON_OBJECT_T := JSON_OBJECT_T();
        v_opts   JSON_OBJECT_T := JSON_OBJECT_T();
        v_prompt VARCHAR2(4000);
        v_word   VARCHAR2(4000);
    BEGIN
        v_prompt :=
            'Classify the question with one word: COUNT, STRONGEST, ' ||
            'TOPREGIONS, ALERTS, FORECAST or OTHER.' || CHR(10) ||
            'Q: How many earthquakes hit Chile? A: COUNT' || CHR(10) ||
            'Q: What was the biggest quake in 2015? A: STRONGEST' || CHR(10) ||
            'Q: Which places have the most earthquakes? A: TOPREGIONS' || CHR(10) ||
            'Q: Show me the latest warnings. A: ALERTS' || CHR(10) ||
            'Q: What do we expect next month? A: FORECAST' || CHR(10) ||
            'Q: Who won the football match? A: OTHER' || CHR(10) ||
            'Q: ' || p_question || ' A:';

        v_opts.put('temperature', 0);
        v_opts.put('num_predict', 8);
        v_json.put('model', 'qwen2.5:0.5b');
        v_json.put('prompt', v_prompt);
        v_json.put('stream', FALSE);
        v_json.put('options', v_opts);
        v_body := v_json.to_string;

        UTL_HTTP.SET_TRANSFER_TIMEOUT(180);
        v_req := UTL_HTTP.BEGIN_REQUEST(
            'http://127.0.0.1:11434/api/generate', 'POST', 'HTTP/1.1');
        UTL_HTTP.SET_HEADER(v_req, 'Content-Type',
            'application/json; charset=utf-8');
        UTL_HTTP.SET_HEADER(v_req, 'Content-Length', LENGTHB(v_body));
        UTL_HTTP.SET_BODY_CHARSET(v_req, 'UTF-8');
        UTL_HTTP.WRITE_TEXT(v_req, v_body);
        v_res := UTL_HTTP.GET_RESPONSE(v_req);
        UTL_HTTP.SET_BODY_CHARSET(v_res, 'UTF-8');

        BEGIN
            LOOP
                UTL_HTTP.READ_TEXT(v_res, v_chunk, 8000);
                v_reply := v_reply || v_chunk;
            END LOOP;
        EXCEPTION
            WHEN UTL_HTTP.END_OF_BODY THEN
                UTL_HTTP.END_RESPONSE(v_res);
        END;

        v_word := UPPER(JSON_OBJECT_T.parse(v_reply).get_string('response'));

        RETURN CASE
            WHEN v_word LIKE '%TOPREGION%' THEN 'TOPREGIONS'
            WHEN v_word LIKE '%STRONGEST%' THEN 'STRONGEST'
            WHEN v_word LIKE '%FORECAST%' THEN 'FORECAST'
            WHEN v_word LIKE '%ALERT%' THEN 'ALERTS'
            WHEN v_word LIKE '%COUNT%' THEN 'COUNT'
            ELSE 'OTHER'
        END;
    END classify;

    PROCEDURE ask(p_user VARCHAR2, p_question VARCHAR2) IS
        v_ok     NUMBER;
        v_intent VARCHAR2(20);
        v_region VARCHAR2(200);
        v_year   NUMBER;
        v_total  NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_ok FROM app_users
         WHERE username = UPPER(p_user) AND is_active = 'Y';
        IF v_ok = 0 THEN
            RAISE_APPLICATION_ERROR(-20050, 'Unknown or inactive user.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('Question: ' || p_question);
                -- PL/SQL rules read common wordings; the AI model handles the rest
        v_intent := CASE
            WHEN NOT REGEXP_LIKE(p_question,
                 'quake|strong|big|alert|warning|forecast|predict|expect|region|countr|place', 'i') THEN 'OTHER'
            WHEN REGEXP_LIKE(p_question, 'forecast|predict|expect|next month', 'i') THEN 'FORECAST'
            WHEN REGEXP_LIKE(p_question, 'alert|warning', 'i') THEN 'ALERTS'
            WHEN REGEXP_LIKE(p_question, 'strongest|biggest|largest', 'i') THEN 'STRONGEST'
            WHEN REGEXP_LIKE(p_question, 'how many|number of', 'i') THEN 'COUNT'
            WHEN REGEXP_LIKE(p_question, 'most', 'i') THEN 'TOPREGIONS'
            ELSE classify(p_question)
        END;
        DBMS_OUTPUT.PUT_LINE('Understood as: ' || v_intent);

        -- Region and year are read from the question by PL/SQL
        SELECT MAX(region_name)
                 KEEP (DENSE_RANK FIRST ORDER BY LENGTH(region_name) DESC)
          INTO v_region
          FROM v_events
         WHERE LENGTH(region_name) > 3
           AND INSTR(LOWER(p_question), LOWER(region_name)) > 0;
        v_year := TO_NUMBER(REGEXP_SUBSTR(p_question, '20[0-9]{2}'));

        IF v_intent = 'COUNT' THEN
            SELECT COUNT(*) INTO v_total FROM v_events
             WHERE (v_region IS NULL OR region_name LIKE v_region || '%')
               AND (v_year IS NULL OR EXTRACT(YEAR FROM event_time) = v_year);
            DBMS_OUTPUT.PUT_LINE('Answer: ' || v_total || ' earthquakes (M5+), '
                || NVL(v_region, 'worldwide') || ', '
                || NVL(TO_CHAR(v_year), '2010 to 2025') || '.');

        ELSIF v_intent = 'STRONGEST' THEN
            FOR x IN (SELECT magnitude, event_time, place FROM v_events
                       WHERE (v_region IS NULL
                              OR region_name LIKE v_region || '%')
                         AND (v_year IS NULL
                              OR EXTRACT(YEAR FROM event_time) = v_year)
                       ORDER BY magnitude DESC NULLS LAST
                       FETCH FIRST 1 ROWS ONLY) LOOP
                DBMS_OUTPUT.PUT_LINE('Answer: M' || x.magnitude || ' on ' ||
                    TO_CHAR(x.event_time, 'YYYY-MM-DD') || ', ' || x.place);
            END LOOP;

        ELSIF v_intent = 'TOPREGIONS' THEN
            DBMS_OUTPUT.PUT_LINE('Answer: the regions with the most events');
            FOR x IN (SELECT region_name, COUNT(*) AS total FROM v_events
                       WHERE v_year IS NULL
                          OR EXTRACT(YEAR FROM event_time) = v_year
                       GROUP BY region_name ORDER BY total DESC
                       FETCH FIRST 5 ROWS ONLY) LOOP
                DBMS_OUTPUT.PUT_LINE('  ' || x.region_name || ': ' || x.total);
            END LOOP;

        ELSIF v_intent = 'ALERTS' THEN
            DBMS_OUTPUT.PUT_LINE('Answer: the latest alerts');
            FOR x IN (SELECT status, event_time, magnitude, place
                        FROM v_alerts
                       ORDER BY event_time DESC
                       FETCH FIRST 5 ROWS ONLY) LOOP
                DBMS_OUTPUT.PUT_LINE('  M' || x.magnitude || ' ' ||
                    TO_CHAR(x.event_time, 'YYYY-MM-DD') || ' ' ||
                    x.status || ' ' || x.place);
            END LOOP;

        ELSIF v_intent = 'FORECAST' THEN
            FOR x IN (SELECT target_month, method, predicted_count
                        FROM v_forecast ORDER BY method) LOOP
                DBMS_OUTPUT.PUT_LINE('Answer: ' || x.method || ' expects about '
                    || ROUND(x.predicted_count) || ' earthquakes in '
                    || TO_CHAR(x.target_month, 'MM-YYYY') || '.');
            END LOOP;

        ELSE
            DBMS_OUTPUT.PUT_LINE('Answer: I can only answer about counts, '
                || 'strongest events, top regions, alerts and the forecast.');
        END IF;
    END ask;

END pkg_ai;
/

SELECT name, type, line, text FROM user_errors;
