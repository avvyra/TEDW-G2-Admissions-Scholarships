-- excludes duplicates from the staging table, and creates a new view in the int schema
-- this sql keeps original stage data unchanged
\set ON_ERROR_STOP on

CREATE SCHEMA IF NOT EXISTS int;

CREATE OR REPLACE VIEW int.int_applicants_dedup AS
SELECT DISTINCT *
FROM stg.stg_applicants;

SELECT count(*) AS unique_applicant_rows
FROM int.int_applicants_dedup;