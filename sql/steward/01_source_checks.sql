-- Read only. Run after source file 01 and save output BEFORE applying file 02.
\set ON_ERROR_STOP on
SELECT current_setting('server_version') AS postgres_version;
WITH expected(tab,cols) AS (VALUES
 ('applicants','applicant_id intake_year full_name feeder_school applied_program applied_on exam_on exam_score result result_on confirmed_on enrolled_on student_id updated_at'),
 ('scholarships','scholarship_id student_id academic_term grant_type grant_percent status updated_at')),
e AS (SELECT tab, unnest(string_to_array(cols,' ')) AS col FROM expected),
a AS (SELECT table_name AS tab,column_name AS col FROM information_schema.columns WHERE table_schema='src' AND table_name IN ('applicants','scholarships'))
SELECT tab,col,CASE WHEN a.col IS NULL THEN 'MISSING' WHEN e.col IS NULL THEN 'NEW' ELSE 'MATCH' END AS contract_status FROM e FULL JOIN a USING(tab,col) ORDER BY tab,col;
SELECT 'applicants' AS feed,count(*) AS raw_rows,count(DISTINCT a) AS distinct_raw_rows,count(*)-count(DISTINCT a) AS exact_extra_copies FROM src.applicants a UNION ALL SELECT 'scholarships',count(*),count(DISTINCT s),count(*)-count(DISTINCT s) FROM src.scholarships s;
SELECT max(updated_at::timestamp) AS newest, (DATE '2026-06-07' - max(updated_at::date)) BETWEEN 0 AND 7 AS fresh_at_initial_load FROM src.applicants;
SELECT applicant_id, exam_on,result,result_on,updated_at FROM src.applicants WHERE applicant_id='AP20260035' ORDER BY updated_at;
