\set ON_ERROR_STOP on
\pset pager off
\pset null '(null)'
-- Run after the file 01 initial mart build and before applying source file 02.
BEGIN;
SELECT current_database() AS database, current_setting('server_version') AS server_version;

\echo === Source and staging counts (before cleaning) ===
WITH counts(feed, source_rows, staged_rows) AS (VALUES
 ('applicants', (SELECT count(*) FROM src.applicants), (SELECT count(*) FROM stg.stg_applicants)),
 ('scholarships', (SELECT count(*) FROM src.scholarships), (SELECT count(*) FROM stg.stg_scholarships)))
SELECT *, source_rows = staged_rows AS counts_match FROM counts;

\echo === Independent input-to-fact reconciliation ===
WITH counts(feed, raw, loaded, rejected, duplicates) AS (VALUES
 ('applicants', (SELECT count(*) FROM src.applicants), (SELECT count(*) FROM mart.fct_application),
  (SELECT count(*) FROM rej.applicants), (SELECT count(*) - count(DISTINCT a) FROM src.applicants a)),
 ('scholarships', (SELECT count(*) FROM src.scholarships), (SELECT count(*) FROM mart.fct_scholarship),
  (SELECT count(*) FROM rej.scholarships), (SELECT count(*) - count(DISTINCT s) FROM src.scholarships s)))
SELECT *, raw - loaded - rejected - duplicates AS difference FROM counts;

SELECT batch_id, feed_name, load_type, watermark_before, watermark_after, rows_examined,
       inserted_rows, updated_rows, rejected_rows, duplicates_removed,
       rows_examined - inserted_rows - updated_rows - rejected_rows - duplicates_removed AS difference
FROM audit.etl_batch_log ORDER BY batch_id;

\echo === Quality tests (zero failures means pass) ===
CREATE TEMP TABLE initial_test_results ON COMMIT DROP AS
WITH tests(category, test_name, failures) AS (VALUES
 ('completeness', 'applicant source/staging multiset differences', (SELECT count(*) FROM (
  (TABLE src.applicants EXCEPT ALL TABLE stg.stg_applicants)
  UNION ALL (TABLE stg.stg_applicants EXCEPT ALL TABLE src.applicants)) d)),
 ('completeness', 'scholarship source/staging multiset differences', (SELECT count(*) FROM (
  (TABLE src.scholarships EXCEPT ALL TABLE stg.stg_scholarships)
  UNION ALL (TABLE stg.stg_scholarships EXCEPT ALL TABLE src.scholarships)) d)),
 ('completeness', 'missing required application values', (SELECT count(*) FROM mart.fct_application
  WHERE NULLIF(btrim(applicant_id), '') IS NULL OR intake_year IS NULL OR applied_date_key IS NULL
     OR student_key IS NULL OR program_key IS NULL OR applicant_profile_key IS NULL)),
 ('completeness', 'missing required scholarship values', (SELECT count(*) FROM mart.fct_scholarship
  WHERE NULLIF(btrim(student_id), '') IS NULL OR term_key IS NULL OR student_key IS NULL)),
 ('uniqueness', 'duplicate applicant groups', (SELECT count(*) FROM (
  SELECT applicant_id FROM mart.fct_application GROUP BY applicant_id HAVING count(*) > 1) d)),
 ('uniqueness', 'duplicate student-term groups', (SELECT count(*) FROM (
  SELECT student_id, term_key FROM mart.fct_scholarship GROUP BY student_id, term_key HAVING count(*) > 1) d)),
 ('validity', 'unresolved application lookup or inconsistent student version', (SELECT count(*)
  FROM mart.fct_application a
  LEFT JOIN shared.dim_program p USING (program_key) LEFT JOIN shared.dim_college c USING (college_key)
  LEFT JOIN mart.dim_applicant_profile ap USING (applicant_profile_key)
  LEFT JOIN mart.dim_feeder_school fs USING (feeder_school_key)
  LEFT JOIN shared.dim_student s USING (student_key)
  LEFT JOIN shared.dim_date enrolled ON enrolled.date_key = a.enrolled_date_key
  LEFT JOIN int.int_applicants_clean ac ON ac.applicant_id = a.applicant_id
  WHERE p.program_key IS NULL OR c.college_key IS NULL OR ap.applicant_profile_key IS NULL
     OR fs.feeder_school_key IS NULL OR s.student_key IS NULL
     OR (a.enrolled_date_key IS NULL AND a.student_key <> -1)
     OR (a.enrolled_date_key IS NOT NULL AND (a.student_key = -1 OR ac.applicant_id IS NULL
         OR s.student_id IS DISTINCT FROM ac.student_id OR enrolled.full_date IS NULL
         OR NOT (s.valid_from <= enrolled.full_date AND enrolled.full_date < s.valid_to))))),
 ('validity', 'unresolved populated application date keys', (SELECT count(*)
  FROM mart.fct_application a CROSS JOIN LATERAL (VALUES (a.applied_date_key), (a.exam_date_key),
   (a.result_date_key), (a.confirmed_date_key), (a.enrolled_date_key)) k(date_key)
  LEFT JOIN shared.dim_date d USING (date_key) WHERE k.date_key IS NOT NULL AND d.date_key IS NULL)),
 ('validity', 'invalid score or result before exam', (SELECT count(*) FROM mart.fct_application
  WHERE exam_score NOT BETWEEN 1 AND 100 OR result_date_key < exam_date_key)),
 ('validity', 'unresolved scholarship lookup or inconsistent student version', (SELECT count(*)
  FROM mart.fct_scholarship f LEFT JOIN shared.dim_term t USING (term_key)
  LEFT JOIN shared.dim_student s USING (student_key)
  WHERE t.start_date IS NULL OR s.student_key IS NULL OR s.student_id IS DISTINCT FROM f.student_id
     OR NOT (s.valid_from <= t.start_date AND t.start_date < s.valid_to))),
 ('freshness', 'applicant extract within 7 days of 2026-06-07', (SELECT CASE
  WHEN DATE '2026-06-07' - max(updated_at::timestamp)::date BETWEEN 0 AND 7 THEN 0 ELSE 1 END
  FROM src.applicants)))
SELECT category, test_name, failures FROM tests;
SELECT *, CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM initial_test_results ORDER BY category, test_name;
SELECT max(updated_at::timestamp) AS latest_applicant_update, DATE '2026-06-07' AS reference_date
FROM src.applicants;

\echo === Cleaning rules: accepted rows whose source representation changed ===
SELECT 'applicants' AS feed, 'canonicalize feeder school' AS rule,
       count(*) FILTER (WHERE source_row->>'feeder_school' IS DISTINCT FROM feeder_school) AS affected_rows
FROM int.int_applicants_clean
UNION ALL SELECT 'applicants', 'normalize program code',
       count(*) FILTER (WHERE source_row->>'applied_program' IS DISTINCT FROM program_code)
FROM int.int_applicants_clean
UNION ALL SELECT 'applicants', 'normalize student ID',
       count(*) FILTER (WHERE student_id IS NOT NULL AND source_row->>'student_id' IS DISTINCT FROM student_id)
FROM int.int_applicants_clean
UNION ALL SELECT 'applicants', 'convert at least one milestone to ISO representation',
       count(*) FILTER (WHERE (applied_date IS NOT NULL AND source_row->>'applied_on' IS DISTINCT FROM applied_date::text)
                          OR (exam_date IS NOT NULL AND source_row->>'exam_on' IS DISTINCT FROM exam_date::text)
                          OR (result_date IS NOT NULL AND source_row->>'result_on' IS DISTINCT FROM result_date::text)
                          OR (confirmed_date IS NOT NULL AND source_row->>'confirmed_on' IS DISTINCT FROM confirmed_date::text)
                          OR (enrolled_date IS NOT NULL AND source_row->>'enrolled_on' IS DISTINCT FROM enrolled_date::text))
FROM int.int_applicants_clean
UNION ALL SELECT 'scholarships', 'normalize term label',
       count(*) FILTER (WHERE source_row->>'academic_term' IS DISTINCT FROM t.term_code)
FROM int.int_scholarships_clean f JOIN shared.dim_term t USING (term_key)
UNION ALL SELECT 'scholarships', 'normalize student ID',
       count(*) FILTER (WHERE source_row->>'student_id' IS DISTINCT FROM student_id)
FROM int.int_scholarships_clean;

\echo === Reject counts by reason and three examples (names omitted) ===
SELECT 'applicants' AS feed, reason, count(*) AS affected_rows
FROM rej.applicants CROSS JOIN LATERAL unnest(reasons) AS r(reason) GROUP BY reason
UNION ALL
SELECT 'scholarships', reason, count(*) FROM rej.scholarships CROSS JOIN LATERAL unnest(reasons) AS r(reason)
GROUP BY reason ORDER BY feed, reason;
SELECT DISTINCT ON (reason) reason, applicant_id, source_row->>'applied_program' AS raw_program,
       source_row->>'exam_score' AS raw_score, source_row->>'exam_on' AS raw_exam_on,
       source_row->>'result_on' AS raw_result_on
FROM rej.applicants CROSS JOIN LATERAL unnest(reasons) AS r(reason)
ORDER BY reason, applicant_id, source_row::text LIMIT 3;

\echo === Mini-dimension samples and approved join path ===
SELECT count(*) AS feeder_schools FROM mart.dim_feeder_school;
SELECT count(*) AS applicant_profiles FROM mart.dim_applicant_profile;
SELECT p.applicant_profile_key, s.feeder_school_name, p.score_band
FROM mart.dim_applicant_profile p JOIN mart.dim_feeder_school s USING (feeder_school_key)
ORDER BY s.feeder_school_name, p.score_band LIMIT 8;
SELECT c.college_code, count(*) FILTER (WHERE a.is_enrolled) AS enrolled_applicants,
       count(*) AS applications_joined
FROM mart.fct_application a JOIN shared.dim_program p USING (program_key)
JOIN shared.dim_college c USING (college_key) JOIN shared.dim_student s ON s.student_key = a.student_key
GROUP BY c.college_code ORDER BY c.college_code;

\echo === Save this fact row and watermark before file 02 ===
SELECT application_key, applicant_id, applicant_profile_key, student_key, applied_date_key,
       exam_date_key, result_date_key, confirmed_date_key, enrolled_date_key, result_status, updated_at
FROM mart.fct_application WHERE applicant_id = 'AP20260035';
DO $$ BEGIN
  IF EXISTS (SELECT FROM initial_test_results WHERE failures <> 0) THEN
    RAISE EXCEPTION 'One or more initial data-quality tests failed; review the test results above.';
  END IF;
END $$;
COMMIT;
