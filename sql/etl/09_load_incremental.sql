\set ON_ERROR_STOP on

-- Incremental applicants load after source/02_admissions_changes.sql.
-- Run 01_staging.sql, 02_deduplicate.sql, 04_clean_applicants.sql,
-- 06_build_local_dimensions.sql and 07_profile_fact_lookups.sql first.

BEGIN;

-- Serialize CDC runs and hold staging stable while selecting and loading this batch.
LOCK TABLE audit.etl_batch_log IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE stg.stg_applicants IN SHARE MODE;

CREATE TEMP TABLE applicant_cdc_bounds ON COMMIT DROP AS
SELECT previous.watermark_after AS watermark_before,
       greatest(previous.watermark_after,
                (SELECT max(btrim(updated_at)::timestamp) FROM stg.stg_applicants)) AS watermark_after
FROM (SELECT watermark_after FROM audit.etl_batch_log WHERE feed_name = 'applicants'
      ORDER BY batch_id DESC LIMIT 1) previous;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM applicant_cdc_bounds WHERE watermark_before IS NOT NULL) THEN
        RAISE EXCEPTION 'CDC requires a committed initial applicant watermark';
    END IF;
END $$;

CREATE TEMP TABLE application_fact_keys_before ON COMMIT DROP AS
SELECT applicant_id FROM mart.fct_application;

CREATE TEMP TABLE incremental_applicants ON COMMIT DROP AS
SELECT to_jsonb(s) AS source_row, nullif(btrim(s.applicant_id), '') AS business_id
FROM stg.stg_applicants s CROSS JOIN applicant_cdc_bounds b
WHERE btrim(s.updated_at)::timestamp > b.watermark_before
  AND btrim(s.updated_at)::timestamp <= b.watermark_after;

-- Deduplicate identical raw records, not business IDs. Quarantine all distinct
-- candidate records for a conflicting ID rather than choosing one arbitrarily.
CREATE TEMP TABLE incremental_distinct ON COMMIT DROP AS
SELECT DISTINCT source_row, business_id FROM incremental_applicants;

CREATE TEMP TABLE incremental_rejected ON COMMIT DROP AS
WITH conflicts AS (
    SELECT business_id FROM incremental_distinct WHERE business_id IS NOT NULL
    GROUP BY business_id HAVING count(*) > 1
)
SELECT d.source_row, d.business_id AS applicant_id,
       CASE WHEN c.business_id IS NOT NULL
            THEN array_append(coalesce(r.reasons, ARRAY[]::text[]), 'CONFLICTING_APPLICANT_RECORDS')
            ELSE r.reasons END AS reasons
FROM incremental_distinct d
LEFT JOIN conflicts c USING (business_id)
LEFT JOIN rej.applicants r USING (source_row)
WHERE c.business_id IS NOT NULL OR r.source_row IS NOT NULL;

CREATE TEMP TABLE applicant_cdc_clean ON COMMIT DROP AS
SELECT a.*
FROM int.int_applicants_clean a
JOIN incremental_distinct d USING (source_row)
WHERE NOT EXISTS (SELECT 1 FROM incremental_rejected r WHERE r.source_row = d.source_row);

-- A cleaned candidate must still satisfy the required fact-key lookups.
DO $$ BEGIN
    IF EXISTS (
        SELECT 1 FROM applicant_cdc_clean a
        WHERE a.applied_date IS NULL OR EXISTS (
            SELECT 1 FROM (VALUES (a.applied_date), (a.exam_date), (a.result_date),
                                  (a.confirmed_date), (a.enrolled_date)) v(day)
            WHERE v.day IS NOT NULL AND NOT EXISTS (
                SELECT 1 FROM shared.dim_date d WHERE d.full_date = v.day))
    ) THEN
        RAISE EXCEPTION 'CDC applicant has a missing applied date or an unmapped milestone date';
    END IF;
END $$;

CREATE TEMP TABLE applicant_cdc_written ON COMMIT DROP AS
WITH profiled AS (
    SELECT a.*,
           CASE
               WHEN a.exam_score IS NULL THEN 'NOT_YET_SCORED'
               WHEN a.exam_score BETWEEN 1 AND 59 THEN '1-59'
               WHEN a.exam_score BETWEEN 60 AND 79 THEN '60-79'
               ELSE '80-100'
           END AS score_band
    FROM applicant_cdc_clean AS a
), written AS (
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
    updated_at = EXCLUDED.updated_at
RETURNING applicant_id
)
SELECT applicant_id FROM written;

-- The batch-log balance constraint makes lost or multiply counted records fail
-- the transaction. Counts are from the actual upsert, not predicted joins.
CREATE TEMP TABLE applicant_cdc_batch ON COMMIT DROP AS
WITH logged AS (
INSERT INTO audit.etl_batch_log (
    feed_name, load_type, watermark_before, watermark_after,
    rows_examined, inserted_rows, updated_rows,
    rejected_rows, duplicates_removed
)
SELECT
    'applicants',
    'CDC',
    watermark_before, watermark_after,
    (SELECT count(*) FROM incremental_applicants),
    (SELECT count(*) FROM applicant_cdc_written w
     WHERE NOT EXISTS (SELECT 1 FROM application_fact_keys_before b WHERE b.applicant_id = w.applicant_id)),
    (SELECT count(*) FROM applicant_cdc_written w
     WHERE EXISTS (SELECT 1 FROM application_fact_keys_before b WHERE b.applicant_id = w.applicant_id)),
    (SELECT count(*) FROM incremental_rejected),
    (SELECT count(*) FROM incremental_applicants) - (SELECT count(*) FROM incremental_distinct)
FROM applicant_cdc_bounds
RETURNING batch_id
)
SELECT batch_id FROM logged;

-- Keep batch-specific rejects independent of the refreshed full-source reject table.
CREATE TABLE IF NOT EXISTS rej.applicant_cdc (
    batch_id bigint REFERENCES audit.etl_batch_log (batch_id),
    source_row jsonb,
    applicant_id text,
    reasons text[] NOT NULL,
    PRIMARY KEY (batch_id, source_row)
);

INSERT INTO rej.applicant_cdc (batch_id, source_row, applicant_id, reasons)
SELECT b.batch_id, r.source_row, r.applicant_id, r.reasons
FROM applicant_cdc_batch b CROSS JOIN incremental_rejected r;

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
