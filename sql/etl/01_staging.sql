-- the very first staging sql, simply reloads source rows
-- this makes staging reruns idempotent, and allows for easy testing of the ETL pipeline
\set ON_ERROR_STOP on

BEGIN;

CREATE SCHEMA IF NOT EXISTS stg;

CREATE TABLE IF NOT EXISTS stg.stg_applicants
    (LIKE src.applicants INCLUDING DEFAULTS);

CREATE TABLE IF NOT EXISTS stg.stg_scholarships
    (LIKE src.scholarships INCLUDING DEFAULTS);

TRUNCATE TABLE stg.stg_applicants, stg.stg_scholarships;

INSERT INTO stg.stg_applicants
SELECT * FROM src.applicants;

INSERT INTO stg.stg_scholarships
SELECT * FROM src.scholarships;

COMMIT;

SELECT 'applicants' AS source, count(*) AS staged_rows
FROM stg.stg_applicants
UNION ALL
SELECT 'scholarships', count(*)
FROM stg.stg_scholarships;