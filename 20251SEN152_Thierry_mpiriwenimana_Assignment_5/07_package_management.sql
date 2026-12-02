select o.object_name,
o.object_type,
o.status,
(select count(*)
from user_source s
where s.name = o.object_name
and s.type = o.object_type) as source_lines,
o.last_ddl_time
from user_objects o
where o.object_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
'REGISTRAR_PKG', 'REPORT_PKG')
order by o.object_name, o.object_type;

-- ---------------------------------------------------------------------
-- 2. which packages depend on reg_constants_pkg and reg_util_pkg
-- ---------------------------------------------------------------------
select name            as dependent_object,
type            as dependent_type,
referenced_name as depends_on,
referenced_type
from user_dependencies
where referenced_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
and name <> referenced_name          -- hide a body pointing to its own spec
order by referenced_name, name, type;

-- ---------------------------------------------------------------------
-- 3. recompile the registrar_pkg body and show it is still valid
-- ---------------------------------------------------------------------
alter package registrar_pkg compile body;

select object_name, object_type, status, last_ddl_time
from user_objects
where object_name = 'REGISTRAR_PKG'
order by object_type;

-- ---------------------------------------------------------------------
-- 4. retire the old assignment 4 standalone functions and procedures
-- ---------------------------------------------------------------------

-- 4a. before: the standalone objects that still exist
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;

-- 4b. proof that no package still uses them (expected: no rows)
select name as package_name, type, referenced_name, referenced_type
from user_dependencies
where type in ('PACKAGE', 'PACKAGE BODY')
and referenced_type in ('FUNCTION', 'PROCEDURE')
and referenced_name in ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT');

-- 4c. drop them (only those that exist, so the script also runs on a
--     fresh database without errors)
declare
v_used number;
begin
for r in (select object_name, object_type
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
and object_name in ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'))
loop
-- safety check: never drop an object a package still uses
select count(*) into v_used
from user_dependencies
where referenced_name = r.object_name
and type in ('PACKAGE', 'PACKAGE BODY');

if v_used = 0 then
execute immediate 'DROP ' || r.object_type || ' ' || r.object_name;
dbms_output.put_line('Dropped ' || r.object_type || ' ' || r.object_name);
else
dbms_output.put_line('KEPT ' || r.object_name || ' - still used by a package');
end if;
end loop;
end;
/

-- 4d. after: list user_objects again
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
order by object_type, object_name;
