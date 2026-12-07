\set ON_ERROR_STOP on

-- Incremental applicants load after source/02_admissions_changes.sql.
-- Run 01_staging.sql, 02_deduplicate.sql, 04_clean_applicants.sql,
-- 06_build_local_dimensions.sql and 07_profile_fact_lookups.sql first.

BEGIN;

CREATE TEMP TABLE application_fact_keys_before ON COMMIT DROP AS
SELECT applicant_id
FROM mart.fct_application;

CREATE TEMP TABLE incremental_applicants ON COMMIT DROP AS
WITH previous AS (
    SELECT watermark_after AS watermark
    FROM audit.etl_batch_log
    WHERE feed_name = 'applicants'
    ORDER BY batch_id DESC
    LIMIT 1
)
SELECT s.*
FROM stg.stg_applicants AS s
CROSS JOIN previous AS p
WHERE btrim(s.updated_at)::timestamp >
      COALESCE(p.watermark, timestamp '1900-01-01');

WITH profiled AS (
    SELECT a.*,
           CASE
               WHEN a.exam_score IS NULL THEN 'NOT_YET_SCORED'
               WHEN a.exam_score BETWEEN 1 AND 59 THEN '1-59'
               WHEN a.exam_score BETWEEN 60 AND 79 THEN '60-79'
               ELSE '80-100'
           END AS score_band
    FROM int.int_applicants_clean AS a
    JOIN incremental_applicants AS i
      ON i.applicant_id = a.applicant_id
)
INSERT INTO mart.fct_application (
    applicant_id, intake_year, program_key, applicant_profile_key, student_key,
    applied_date_key, exam_date_key, result_date_key, confirmed_date_key,
    enrolled_date_key, exam_score, result_status,
    days_applied_to_exam, days_exam_to_result,
    days_result_to_confirmed, days_confirmed_to_enrolled,
    is_exam_taken, is_accepted, is_confirmed, is_enrolled, updated_at
)
SELECT
    a.applicant_id,
    a.intake_year,
    p.program_key,
    ap.applicant_profile_key,
    CASE WHEN a.enrolled_date IS NULL THEN -1 ELSE s.student_key END,
    ad.date_key,
    ex.date_key,
    rd.date_key,
    cd.date_key,
    ed.date_key,
    a.exam_score::smallint,
    a.result,
    a.exam_date - a.applied_date,
    a.result_date - a.exam_date,
    a.confirmed_date - a.result_date,
    a.enrolled_date - a.confirmed_date,
    a.exam_date IS NOT NULL,
    COALESCE(a.result = 'ACCEPTED', false),
    a.confirmed_date IS NOT NULL,
    a.enrolled_date IS NOT NULL,
    a.updated_at
FROM profiled AS a
JOIN shared.dim_program AS p
  ON p.program_code = a.program_code
JOIN mart.dim_feeder_school AS fs
  ON fs.feeder_school_name = a.feeder_school
JOIN mart.dim_applicant_profile AS ap
  ON ap.feeder_school_key = fs.feeder_school_key
 AND ap.score_band = a.score_band
LEFT JOIN shared.dim_student AS s
  ON a.enrolled_date IS NOT NULL
 AND s.student_id = a.student_id
 AND s.valid_from <= a.enrolled_date
 AND a.enrolled_date < s.valid_to
LEFT JOIN shared.dim_date AS ad ON ad.full_date = a.applied_date
LEFT JOIN shared.dim_date AS ex ON ex.full_date = a.exam_date
LEFT JOIN shared.dim_date AS rd ON rd.full_date = a.result_date
LEFT JOIN shared.dim_date AS cd ON cd.full_date = a.confirmed_date
LEFT JOIN shared.dim_date AS ed ON ed.full_date = a.enrolled_date
ON CONFLICT (applicant_id) DO UPDATE SET
    intake_year = EXCLUDED.intake_year,
    program_key = EXCLUDED.program_key,
    applicant_profile_key = EXCLUDED.applicant_profile_key,
    student_key = EXCLUDED.student_key,
    applied_date_key = EXCLUDED.applied_date_key,
    exam_date_key = EXCLUDED.exam_date_key,
    result_date_key = EXCLUDED.result_date_key,
    confirmed_date_key = EXCLUDED.confirmed_date_key,
    enrolled_date_key = EXCLUDED.enrolled_date_key,
    exam_score = EXCLUDED.exam_score,
    result_status = EXCLUDED.result_status,
    days_applied_to_exam = EXCLUDED.days_applied_to_exam,
    days_exam_to_result = EXCLUDED.days_exam_to_result,
    days_result_to_confirmed = EXCLUDED.days_result_to_confirmed,
    days_confirmed_to_enrolled = EXCLUDED.days_confirmed_to_enrolled,
    is_exam_taken = EXCLUDED.is_exam_taken,
    is_accepted = EXCLUDED.is_accepted,
    is_confirmed = EXCLUDED.is_confirmed,
    is_enrolled = EXCLUDED.is_enrolled,
    updated_at = EXCLUDED.updated_at;

INSERT INTO audit.etl_batch_log (
    feed_name, load_type, watermark_before, watermark_after,
    rows_examined, inserted_rows, updated_rows,
    rejected_rows, duplicates_removed
)
SELECT
    'applicants',
    'CDC',
    (SELECT watermark_after FROM audit.etl_batch_log
     WHERE feed_name = 'applicants'
     ORDER BY batch_id DESC LIMIT 1),
    (SELECT max(btrim(updated_at)::timestamp) FROM stg.stg_applicants),
    (SELECT count(*) FROM incremental_applicants),
    (SELECT count(*)
     FROM int.int_applicants_clean AS a
     JOIN incremental_applicants AS i
       ON i.applicant_id = a.applicant_id
     WHERE NOT EXISTS (
         SELECT 1 FROM application_fact_keys_before AS b
         WHERE b.applicant_id = a.applicant_id
     )),
    (SELECT count(*)
     FROM int.int_applicants_clean AS a
     JOIN incremental_applicants AS i
       ON i.applicant_id = a.applicant_id
     WHERE EXISTS (
         SELECT 1 FROM application_fact_keys_before AS b
         WHERE b.applicant_id = a.applicant_id
     )),
    (SELECT count(*)
     FROM incremental_applicants AS i
     WHERE EXISTS (
         SELECT 1 FROM rej.applicants AS r
         WHERE r.applicant_id = i.applicant_id
     )),
    (SELECT count(*) FROM incremental_applicants)
        - (SELECT count(DISTINCT applicant_id) FROM incremental_applicants);

COMMIT;

SELECT
    batch_id, feed_name, load_type, watermark_before, watermark_after,
    rows_examined, inserted_rows, updated_rows, rejected_rows,
    duplicates_removed,
    rows_examined - inserted_rows - updated_rows
        - rejected_rows - duplicates_removed AS difference
FROM audit.etl_batch_log
WHERE feed_name = 'applicants'
ORDER BY batch_id DESC
LIMIT 1;
