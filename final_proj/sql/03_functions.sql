

-- fn_to_number
CREATE OR REPLACE FUNCTION fn_to_number (p_text IN VARCHAR2)
RETURN NUMBER
IS
    l_decimal  VARCHAR2(1) := SUBSTR(TO_CHAR(1.5), 2, 1);
    l_clean    VARCHAR2(100);
BEGIN
    l_clean := TRIM(REPLACE(p_text, CHR(13)));
    IF l_clean IS NULL THEN
        RETURN NULL;
    END IF;
    RETURN TO_NUMBER(REPLACE(l_clean, '.', l_decimal));
EXCEPTION
    WHEN VALUE_ERROR OR INVALID_NUMBER THEN
        RETURN NULL;
END fn_to_number;
/

-- fn_to_date
CREATE OR REPLACE FUNCTION fn_to_date (
    p_text    IN VARCHAR2,
    p_format  IN VARCHAR2 DEFAULT 'YYYY-MM-DD HH24:MI:SS'
) RETURN DATE
IS
    l_clean  VARCHAR2(100) := TRIM(REPLACE(p_text, CHR(13)));
BEGIN
    IF l_clean IS NULL THEN
        RETURN NULL;
    END IF;
    RETURN TO_DATE(l_clean, p_format);
EXCEPTION
    WHEN OTHERS THEN
        RETURN NULL;
END fn_to_date;
/

-- fn_kelvin_to_celsius
CREATE OR REPLACE FUNCTION fn_kelvin_to_celsius (p_kelvin IN NUMBER)
RETURN NUMBER
IS
BEGIN
    RETURN ROUND(p_kelvin - 273.15, 2);
END fn_kelvin_to_celsius;
/

-- fn_is_holiday
CREATE OR REPLACE FUNCTION fn_is_holiday (p_ts IN DATE)
RETURN VARCHAR2
IS
    l_count  NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO   l_count
    FROM   holidays
    WHERE  holiday_date = TRUNC(p_ts);

    IF l_count > 0 THEN
        RETURN 'Y';
    END IF;
    RETURN 'N';
END fn_is_holiday;
/

-- fn_user_id
CREATE OR REPLACE FUNCTION fn_user_id (p_username IN VARCHAR2)
RETURN NUMBER
IS
    l_id  app_users.user_id%TYPE;
BEGIN
    SELECT user_id
    INTO   l_id
    FROM   app_users
    WHERE  username = LOWER(TRIM(p_username));
    RETURN l_id;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_user_id;
/

-- fn_road_id
CREATE OR REPLACE FUNCTION fn_road_id (
    p_road_name  IN VARCHAR2 DEFAULT 'I-94',
    p_direction  IN VARCHAR2 DEFAULT 'WB'
) RETURN NUMBER
IS
    l_id  roads.road_id%TYPE;
BEGIN
    SELECT road_id
    INTO   l_id
    FROM   roads
    WHERE  road_name = p_road_name
    AND    direction = p_direction;
    RETURN l_id;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_road_id;
/

-- fn_overlapping_permit
CREATE OR REPLACE FUNCTION fn_overlapping_permit (
    p_location_id  IN NUMBER,
    p_start        IN DATE,
    p_end          IN DATE,
    p_exclude_id   IN NUMBER DEFAULT NULL
) RETURN NUMBER
IS
    l_id  NUMBER;
BEGIN
    SELECT MIN(permit_id)
    INTO   l_id
    FROM   roadwork_permits
    WHERE  location_id = p_location_id
    AND    status      = 'APPROVED'
    AND    start_ts    < p_end
    AND    end_ts      > p_start
    AND    permit_id  <> NVL(p_exclude_id, -1);
    RETURN l_id;
END fn_overlapping_permit;
/
