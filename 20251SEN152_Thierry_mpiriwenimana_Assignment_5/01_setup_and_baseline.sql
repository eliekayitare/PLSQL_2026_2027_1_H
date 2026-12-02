select s.first_name||''||s.last_name AS full_name,count(NVL(e.status,0)) AS number_of_enrollments,
sum(c.credits) AS total,(sum(c.credits *150000)) AS tution
from students s
left join enrollments e on e.student_id=s.student_id AND e.status='Active'
left join courses c on e.course_id=c.course_id
where s.student_id between 1001 and 1010
group by s.first_name,s.last_name,s.student_id;


--(ii)

SELECT 
    c.course_id,
    c.course_name,
    SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END) AS count_a,
    SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS count_b,
    SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS count_c,
    SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS count_d,
    SUM(CASE WHEN e.score < 60 THEN 1 ELSE 0 END) AS count_f,
    SUM(CASE WHEN e.score IS NULL THEN 1 ELSE 0 END) AS ungraded
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
LEFT JOIN departments d ON d.department_name = c.department
WHERE d.department_name = 'Computer Science'
GROUP BY c.course_id, c.course_name;

--(iii)
SELECT object_name, object_type, status 
FROM user_objects 
WHERE object_type IN ('FUNCTION', 'PROCEDURE');
