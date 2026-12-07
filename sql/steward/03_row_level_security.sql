\set ON_ERROR_STOP on

-- College dean sees only applicants whose program belongs to that dean's college.
-- Example role uses CCS. Replace CCS with another college for other tests.
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'college_dean_ccs') THEN
        CREATE ROLE college_dean_ccs NOLOGIN;
    END IF;
END;
$$;

GRANT USAGE ON SCHEMA mart, shared TO college_dean_ccs;
GRANT SELECT ON mart.fct_application TO college_dean_ccs;
GRANT SELECT ON shared.dim_program, shared.dim_college TO college_dean_ccs;

ALTER TABLE mart.fct_application ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS college_dean_application_policy ON mart.fct_application;

CREATE POLICY college_dean_application_policy
ON mart.fct_application
FOR SELECT
USING (
    program_key IN (
        SELECT p.program_key
        FROM shared.dim_program AS p
        JOIN shared.dim_college AS c
          ON c.college_key = p.college_key
        WHERE c.college_code = 'CCS'
    )
);

-- Test in psql by owner and role:
-- SELECT current_user, count(*) FROM mart.fct_application;
