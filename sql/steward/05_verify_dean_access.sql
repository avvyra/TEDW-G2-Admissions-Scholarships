\set ON_ERROR_STOP on
-- Run the same file via two separate psql logins: fact owner and CCS dean.
SELECT current_user AS login, c.college_code, count(*) AS visible_applications
FROM mart.fct_application a JOIN shared.dim_program p USING (program_key)
JOIN shared.dim_college c USING (college_key)
GROUP BY c.college_code ORDER BY c.college_code;

SELECT current_user AS login, count(*) AS non_ccs_applications
FROM mart.fct_application a JOIN shared.dim_program p USING (program_key)
JOIN shared.dim_college c USING (college_key)
WHERE c.college_code <> 'CCS';

SELECT current_user AS login,
       has_schema_privilege(current_user, 'src', 'USAGE') AS source_access,
       has_schema_privilege(current_user, 'stg', 'USAGE') AS staging_access,
       has_schema_privilege(current_user, 'rej', 'USAGE') AS reject_access,
       has_table_privilege(current_user, 'mart.v_governed_accepted_applications', 'SELECT') AS governed_view_access;
