-- the sql that finally handles normalization
-- of valid applicants
-- still retains rejected applicants in a separate table for review and audit
\set ON_ERROR_STOP on

BEGIN;

CREATE SCHEMA IF NOT EXISTS int;
CREATE SCHEMA IF NOT EXISTS rej;

CREATE OR REPLACE FUNCTION int.parse_source_date(raw_date text)
RETURNS date
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    value_text text := NULLIF(btrim(raw_date), '');
    year_no integer;
    month_no integer;
    day_no integer;
    days_in_month integer;
BEGIN
    IF value_text IS NULL THEN
        RETURN NULL;
    ELSIF value_text ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN
        year_no := substring(value_text FROM 1 FOR 4)::integer;
        month_no := substring(value_text FROM 6 FOR 2)::integer;
        day_no := substring(value_text FROM 9 FOR 2)::integer;
    ELSIF value_text ~ '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$' THEN
        month_no := split_part(value_text, '/', 1)::integer;
        day_no := split_part(value_text, '/', 2)::integer;
        year_no := split_part(value_text, '/', 3)::integer;
    ELSIF value_text ~ '^[0-9]{1,2}-[[:alpha:]]{3}-[0-9]{4}$' THEN
        day_no := split_part(value_text, '-', 1)::integer;
        month_no := CASE upper(split_part(value_text, '-', 2))
            WHEN 'JAN' THEN 1 WHEN 'FEB' THEN 2 WHEN 'MAR' THEN 3
            WHEN 'APR' THEN 4 WHEN 'MAY' THEN 5 WHEN 'JUN' THEN 6
            WHEN 'JUL' THEN 7 WHEN 'AUG' THEN 8 WHEN 'SEP' THEN 9
            WHEN 'OCT' THEN 10 WHEN 'NOV' THEN 11 WHEN 'DEC' THEN 12
        END;
        year_no := split_part(value_text, '-', 3)::integer;
    ELSE
        RETURN NULL;
    END IF;

    -- Parse found date formats and return NULL for invalid calendar dates.
    IF year_no IS NULL
        OR month_no IS NULL
        OR day_no IS NULL
        OR year_no NOT BETWEEN 1 AND 9999
        OR month_no NOT BETWEEN 1 AND 12 THEN
            RETURN NULL;
        END IF;

    days_in_month := CASE
        WHEN month_no = 2 THEN
            CASE
                WHEN year_no % 400 = 0
                  OR (year_no % 4 = 0 AND year_no % 100 <> 0) THEN 29
                ELSE 28
            END
        WHEN month_no IN (4, 6, 9, 11) THEN 30
        ELSE 31
    END;

    IF day_no NOT BETWEEN 1 AND days_in_month THEN
        RETURN NULL;
    END IF;

    RETURN make_date(year_no, month_no, day_no);
END;
$$;

CREATE OR REPLACE VIEW int.int_applicants_normalized AS
WITH raw_rows AS (
    SELECT
        a.*,
        to_jsonb(a) AS source_row,
        upper(regexp_replace(btrim(a.feeder_school), '\s+', ' ', 'g')) AS school_text
    FROM int.int_applicants_dedup AS a
),
school_aliases AS (
    SELECT
        r.*,
        CASE r.school_text
            WHEN 'BAGONG SILANG NATIONAL HS'
                THEN 'BAGONG SILANG NATIONAL HIGH SCHOOL'
            WHEN 'DALISAY CHRISTIAN ACAD.'
                THEN 'DALISAY CHRISTIAN ACADEMY'
            WHEN 'MABINI SCIENCE HS'
                THEN 'MABINI SCIENCE HIGH SCHOOL'
            WHEN 'SAN ROQUE ACAD.'
                THEN 'SAN ROQUE ACADEMY'
            ELSE r.school_text
        END AS school_key
    FROM raw_rows AS r
)
SELECT
    source_row,
    NULLIF(btrim(applicant_id), '') AS applicant_id,
    CASE
        WHEN btrim(intake_year) IN ('2025', '2026')
            THEN btrim(intake_year)::smallint
    END AS intake_year,
    full_name,
    CASE school_key
        WHEN 'AMIHAN MONTESSORI SCHOOL' THEN 'Amihan Montessori School'
        WHEN 'BAGONG SILANG NATIONAL HIGH SCHOOL' THEN 'Bagong Silang National High School'
        WHEN 'BANAHAW VALLEY SCHOOL' THEN 'Banahaw Valley School'
        WHEN 'COLEGIO DE SANTA CLARA' THEN 'Colegio de Santa Clara'
        WHEN 'DALISAY CHRISTIAN ACADEMY' THEN 'Dalisay Christian Academy'
        WHEN 'KALAYAAN TECHNICAL HIGH SCHOOL' THEN 'Kalayaan Technical High School'
        WHEN 'LIWANAG INTEGRATED SCHOOL' THEN 'Liwanag Integrated School'
        WHEN 'MABINI SCIENCE HIGH SCHOOL' THEN 'Mabini Science High School'
        WHEN 'MAKILING PREPARATORY SCHOOL' THEN 'Makiling Preparatory School'
        WHEN 'RIZAL HEIGHTS SENIOR HIGH' THEN 'Rizal Heights Senior High'
        WHEN 'SAN ROQUE ACADEMY' THEN 'San Roque Academy'
        WHEN 'TALA LEARNING CENTER' THEN 'Tala Learning Center'
    END AS feeder_school,
    NULLIF(upper(btrim(applied_program)), '') AS program_code,
    int.parse_source_date(applied_on) AS applied_date,
    int.parse_source_date(exam_on) AS exam_date,
    CASE
        WHEN ltrim(btrim(exam_score), '0') ~ '^[1-9][0-9]{0,2}$'
            THEN ltrim(btrim(exam_score), '0')::numeric
    END AS exam_score,
    NULLIF(upper(btrim(result)), '') AS result,
    int.parse_source_date(result_on) AS result_date,
    int.parse_source_date(confirmed_on) AS confirmed_date,
    int.parse_source_date(enrolled_on) AS enrolled_date,
    NULLIF(upper(btrim(student_id)), '') AS student_id,
    btrim(updated_at)::timestamp AS updated_at
FROM school_aliases;

CREATE OR REPLACE VIEW int.int_applicant_issues AS
WITH assessed AS (
    SELECT
        n.*,
        array_remove(ARRAY[
            CASE
                WHEN NULLIF(btrim(n.applicant_id), '') IS NULL
                    THEN 'MISSING_APPLICANT_ID'
            END,
            CASE
                WHEN n.intake_year IS NULL THEN 'INVALID_INTAKE_YEAR'
            END,
            CASE
                WHEN n.feeder_school IS NULL THEN 'UNMAPPED_FEEDER_SCHOOL'
            END,
            CASE
                WHEN n.program_code IS NULL
                  OR NOT EXISTS (
                      SELECT 1
                      FROM shared.dim_program AS p
                      WHERE p.program_code = n.program_code
                  )
                    THEN 'UNKNOWN_OR_MISSING_PROGRAM'
            END,
            CASE
                WHEN NULLIF(btrim(n.source_row ->> 'exam_score'), '') IS NOT NULL
                 AND (n.exam_score IS NULL OR n.exam_score NOT BETWEEN 1 AND 100)
                    THEN 'INVALID_EXAM_SCORE'
            END,
            CASE
                WHEN n.result IS NOT NULL
                 AND n.result NOT IN ('ACCEPTED', 'WAITLISTED', 'REJECTED')
                    THEN 'INVALID_RESULT'
            END,
            CASE
                WHEN n.student_id IS NOT NULL
                 AND (
                     n.student_id !~ '^S[0-9]{7}$'
                     OR NOT EXISTS (
                         SELECT 1
                         FROM shared.dim_student AS s
                         WHERE s.student_id = n.student_id
                     )
                 )
                    THEN 'INVALID_OR_UNKNOWN_STUDENT_ID'
            END,
            CASE
                WHEN (
                    NULLIF(btrim(n.source_row ->> 'applied_on'), '') IS NOT NULL
                    AND n.applied_date IS NULL
                ) OR (
                    NULLIF(btrim(n.source_row ->> 'exam_on'), '') IS NOT NULL
                    AND n.exam_date IS NULL
                ) OR (
                    NULLIF(btrim(n.source_row ->> 'result_on'), '') IS NOT NULL
                    AND n.result_date IS NULL
                ) OR (
                    NULLIF(btrim(n.source_row ->> 'confirmed_on'), '') IS NOT NULL
                    AND n.confirmed_date IS NULL
                ) OR (
                    NULLIF(btrim(n.source_row ->> 'enrolled_on'), '') IS NOT NULL
                    AND n.enrolled_date IS NULL
                )
                    THEN 'INVALID_MILESTONE_DATE'
            END,
            CASE
                WHEN n.exam_date IS NOT NULL
                 AND n.result_date IS NOT NULL
                 AND n.result_date < n.exam_date
                    THEN 'RESULT_BEFORE_EXAM'
            END
        ], NULL::text) AS reasons
    FROM int.int_applicants_normalized AS n
)
SELECT applicant_id, source_row, reasons
FROM assessed
WHERE cardinality(reasons) > 0;

CREATE OR REPLACE VIEW int.int_applicants_clean AS
SELECT n.*
FROM int.int_applicants_normalized AS n
WHERE NOT EXISTS (
    SELECT 1
    FROM int.int_applicant_issues AS i
    WHERE i.source_row = n.source_row
);

CREATE TABLE IF NOT EXISTS rej.applicants (
    source_row jsonb PRIMARY KEY,
    applicant_id text,
    reasons text[] NOT NULL
);

TRUNCATE TABLE rej.applicants;

INSERT INTO rej.applicants (source_row, applicant_id, reasons)
SELECT source_row, applicant_id, reasons
FROM int.int_applicant_issues;

COMMIT;

WITH counts AS (
    SELECT
        (SELECT count(*) FROM stg.stg_applicants) AS source_rows,
        (SELECT count(*) FROM int.int_applicants_dedup) AS deduplicated_rows,
        (SELECT count(*) FROM int.int_applicants_clean) AS loaded_rows,
        (SELECT count(*) FROM rej.applicants) AS rejected_rows
),
audit_totals AS (
    SELECT
        source_rows,
        loaded_rows,
        rejected_rows,
        source_rows - deduplicated_rows AS duplicates_removed
    FROM counts
)
SELECT
    source_rows,
    loaded_rows,
    rejected_rows,
    duplicates_removed,
    source_rows - loaded_rows - rejected_rows - duplicates_removed AS difference
FROM audit_totals;

SELECT reason, count(*) AS applicant_rows_touched
FROM rej.applicants AS r
CROSS JOIN LATERAL unnest(r.reasons) AS u(reason)
GROUP BY reason
ORDER BY reason;

SELECT applicant_id, reasons, source_row
FROM rej.applicants
ORDER BY applicant_id NULLS FIRST
LIMIT 3;