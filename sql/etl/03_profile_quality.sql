-- SQL File for read-only profiling scripts
-- helps in creating what needs to
-- be normalized by the ETL engineer

-- Profile Applicants
-- this sql is to find invalid/missing programs and scores and identifies the date formats
-- and to profile the date formats present in the milestone date columns
-- useful setup before applying cleaning and reject rules in the next steps of the ETL pipeline
\set ON_ERROR_STOP on

-- Programs with no match in the shared dimension.
SELECT count(*) AS unknown_or_missing_program_rows
FROM int.int_applicants_dedup AS a
WHERE NULLIF(btrim(a.applied_program), '') IS NULL
   OR NOT EXISTS (
       SELECT 1
       FROM shared.dim_program AS p
       WHERE upper(btrim(p.program_code)) = upper(btrim(a.applied_program))
   );

-- Nonblank exam scores that are not whole numbers from 1 to 100.
SELECT count(*) AS invalid_score_rows
FROM int.int_applicants_dedup AS a
WHERE NULLIF(btrim(a.exam_score), '') IS NOT NULL
  AND CASE
        WHEN btrim(a.exam_score) ~ '^[0-9]+$'
          THEN btrim(a.exam_score)::numeric NOT BETWEEN 1 AND 100
        ELSE true
      END;

-- Show the formats present in each milestone date column.
WITH date_values AS (
    SELECT d.field_name, NULLIF(btrim(d.raw_value), '') AS raw_value
    FROM int.int_applicants_dedup AS a
    CROSS JOIN LATERAL (VALUES
        ('applied_on',   a.applied_on),
        ('exam_on',      a.exam_on),
        ('result_on',    a.result_on),
        ('confirmed_on', a.confirmed_on),
        ('enrolled_on',  a.enrolled_on)
    ) AS d(field_name, raw_value)
)
SELECT
    field_name,
    CASE
        WHEN raw_value IS NULL THEN 'blank'
        WHEN raw_value ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN 'YYYY-MM-DD'
        WHEN raw_value ~ '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$' THEN 'M/D/YYYY'
        WHEN raw_value ~ '^[0-9]{1,2}-[[:alpha:]]{3}-[0-9]{4}$' THEN 'D-Mon-YYYY'
        ELSE 'other'
    END AS detected_format,
    count(*) AS rows
FROM date_values
GROUP BY field_name, detected_format
ORDER BY field_name, detected_format;

-- Profile Dates
-- sql to identify chronology (date) violations (result date before exam date errors)
-- converts first the supported source date formats to help with the comparison

\set ON_ERROR_STOP on

WITH parsed AS (
    SELECT
        applicant_id,
        exam_on,
        result_on,
        CASE
            WHEN NULLIF(btrim(exam_on), '') IS NULL THEN NULL
            WHEN btrim(exam_on) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
                THEN to_date(btrim(exam_on), 'YYYY-MM-DD')
            WHEN btrim(exam_on) ~ '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$'
                THEN to_date(btrim(exam_on), 'MM/DD/YYYY')
            WHEN btrim(exam_on) ~ '^[0-9]{1,2}-[[:alpha:]]{3}-[0-9]{4}$'
                THEN to_date(btrim(exam_on), 'DD-Mon-YYYY')
        END AS exam_date,
        CASE
            WHEN NULLIF(btrim(result_on), '') IS NULL THEN NULL
            WHEN btrim(result_on) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
                THEN to_date(btrim(result_on), 'YYYY-MM-DD')
            WHEN btrim(result_on) ~ '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$'
                THEN to_date(btrim(result_on), 'MM/DD/YYYY')
            WHEN btrim(result_on) ~ '^[0-9]{1,2}-[[:alpha:]]{3}-[0-9]{4}$'
                THEN to_date(btrim(result_on), 'DD-Mon-YYYY')
        END AS result_date
    FROM int.int_applicants_dedup
)
SELECT applicant_id, exam_on, exam_date, result_on, result_date
FROM parsed
WHERE exam_date IS NOT NULL
  AND result_date IS NOT NULL
  AND result_date < exam_date
ORDER BY applicant_id;

-- Profile Aliases
-- simply inspects actual source spellings so aliases are mapped properly by rules
\set ON_ERROR_STOP on

SELECT
    quote_nullable(feeder_school) AS raw_school,
    length(feeder_school) AS value_length,
    count(*) AS applicant_rows
FROM int.int_applicants_dedup
GROUP BY feeder_school
ORDER BY lower(feeder_school), feeder_school;

SELECT
    quote_nullable(applied_program) AS raw_program,
    count(*) AS applicant_rows
FROM int.int_applicants_dedup
GROUP BY applied_program
ORDER BY lower(applied_program), applied_program;

-- Profile Scholarships
-- simply inspects and profiles the source scholarship data
-- and freshness to support ETL development and validation
\set ON_ERROR_STOP on

-- Exact duplicate scholarship copies.
WITH copies AS (
    SELECT to_jsonb(s) AS raw_row, count(*) AS copy_count
    FROM stg.stg_scholarships AS s
    GROUP BY to_jsonb(s)
)
SELECT
    COALESCE(sum(copy_count - 1), 0) AS exact_duplicate_copies,
    count(*) FILTER (WHERE copy_count > 1) AS duplicate_groups
FROM copies;

-- Raw term values, to identify supported aliases.
SELECT quote_nullable(academic_term) AS raw_term, count(*) AS rows
FROM stg.stg_scholarships
GROUP BY academic_term
ORDER BY lower(academic_term), academic_term;

-- Student IDs that do not match a shared student after trim/uppercase.
WITH ids AS (
    SELECT 'applicants' AS source, student_id
    FROM int.int_applicants_dedup
    WHERE NULLIF(btrim(student_id), '') IS NOT NULL

    UNION ALL

    SELECT 'scholarships', student_id
    FROM stg.stg_scholarships
    WHERE NULLIF(btrim(student_id), '') IS NOT NULL
)
SELECT
    source,
    quote_nullable(student_id) AS raw_student_id,
    count(*) AS rows
FROM ids
WHERE upper(btrim(student_id)) !~ '^S[0-9]{7}$'
   OR NOT EXISTS (
       SELECT 1
       FROM shared.dim_student AS d
       WHERE d.student_id = upper(btrim(ids.student_id))
   )
GROUP BY source, student_id
ORDER BY source, student_id;

-- Latest source watermark candidates.
SELECT 'applicants' AS feed, max(updated_at) AS latest_updated_at
FROM stg.stg_applicants
UNION ALL
SELECT 'scholarships', max(updated_at)
FROM stg.stg_scholarships;

-- Profile Applicant Keys
-- just confirms if deduplicated applicant set has one usable ID per row
-- (no conflicts or missing applicants ID)
\set ON_ERROR_STOP on

SELECT applicant_id, count(*) AS distinct_rows
FROM int.int_applicants_dedup
GROUP BY applicant_id
HAVING count(*) > 1
    OR NULLIF(btrim(applicant_id), '') IS NULL
ORDER BY applicant_id;

-- Profile Applicant Values
-- verifies the source values against the documented intake years and result values
-- lists the values that should match allowed values, and nulls for unreleased results
\set ON_ERROR_STOP on

SELECT field_name, raw_value, rows
FROM (
    SELECT
        'intake_year' AS field_name,
        quote_nullable(intake_year) AS raw_value,
        count(*) AS rows
    FROM int.int_applicants_dedup
    GROUP BY intake_year

    UNION ALL

    SELECT
        'result',
        quote_nullable(result),
        count(*)
    FROM int.int_applicants_dedup
    GROUP BY result
) AS values_by_field
ORDER BY field_name, raw_value;

-- Profile scholarship vocabularies and normalized student-term grain.
SELECT field_name, raw_value, rows
FROM (
    SELECT 'grant_type' AS field_name,
           quote_nullable(grant_type) AS raw_value,
           count(*) AS rows
    FROM stg.stg_scholarships
    GROUP BY grant_type

    UNION ALL

    SELECT 'status', quote_nullable(status), count(*)
    FROM stg.stg_scholarships
    GROUP BY status

    UNION ALL

    SELECT 'grant_percent', quote_nullable(grant_percent), count(*)
    FROM stg.stg_scholarships
    GROUP BY grant_percent
) AS values_by_field
ORDER BY field_name, raw_value;

WITH normalized AS (
    SELECT
        upper(btrim(student_id)) AS student_id,
        scholarship_id,
        CASE lower(regexp_replace(btrim(academic_term), '\s+', ' ', 'g'))
            WHEN '2025-1' THEN '2025-1'
            WHEN '1st semester 2025-2026' THEN '2025-1'
            WHEN '2025-2026 1st sem' THEN '2025-1'
            WHEN 'ay2025-26 s1' THEN '2025-1'
            WHEN '2025-2' THEN '2025-2'
            WHEN '2nd semester 2025-2026' THEN '2025-2'
            WHEN '2025-2026 2nd sem' THEN '2025-2'
            WHEN 'ay2025-26 s2' THEN '2025-2'
        END AS term_code
    FROM stg.stg_scholarships
)
SELECT
    student_id,
    term_code,
    count(*) AS rows,
    array_agg(scholarship_id ORDER BY scholarship_id) AS scholarship_ids
FROM normalized
WHERE term_code IS NOT NULL
GROUP BY student_id, term_code
HAVING count(*) > 1
ORDER BY student_id, term_code;