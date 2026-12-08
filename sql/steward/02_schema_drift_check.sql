\set ON_ERROR_STOP on

-- Compares source columns with staging columns and expected staging columns.
-- A new source column or missing staging column appears immediately.
WITH staging_expectations AS (
    SELECT 'src'::text AS table_schema, 'applicants'::text AS table_name, column_name
    FROM (VALUES
        ('applicant_id'), ('intake_year'), ('full_name'), ('feeder_school'),
        ('applied_program'), ('applied_on'), ('exam_on'), ('exam_score'),
        ('result'), ('result_on'), ('confirmed_on'), ('enrolled_on'),
        ('student_id'), ('updated_at')
    ) AS expected(column_name)
    UNION ALL
    SELECT 'src', 'scholarships', column_name
    FROM (VALUES
        ('scholarship_id'), ('student_id'), ('academic_term'),
        ('grant_type'), ('grant_percent'), ('status'), ('updated_at')
    ) AS expected(column_name)
),
source_vs_staging AS (
    SELECT
        s.table_schema,
        s.table_name,
        s.column_name,
        CASE
            WHEN s.column_name IN (
                SELECT e.column_name
                FROM staging_expectations AS e
                WHERE e.table_schema = s.table_schema
                  AND e.table_name = s.table_name
            ) THEN 'EXPECTED'
            ELSE 'NEW_OR_UNEXPECTED'
        END AS status
    FROM information_schema.columns AS s
    WHERE s.table_schema = 'src'
),
missing_expected AS (
    SELECT
        e.table_schema,
        e.table_name,
        e.column_name,
        'MISSING_SOURCE_COLUMN'::text AS status
    FROM staging_expectations AS e
    WHERE NOT EXISTS (
        SELECT 1
        FROM information_schema.columns AS c
        WHERE c.table_schema = e.table_schema
          AND c.table_name = e.table_name
          AND c.column_name = e.column_name
    )
)
SELECT * FROM source_vs_staging
UNION ALL
SELECT * FROM missing_expected
UNION ALL
SELECT
    e.table_schema,
    e.table_name,
    e.column_name,
    'MISSING_STAGING_COLUMN'::text AS status
FROM staging_expectations AS e
WHERE NOT EXISTS (
    SELECT 1
    FROM information_schema.columns AS c
    WHERE c.table_schema = 'stg'
      AND c.table_name = 'stg_' || e.table_name
      AND c.column_name = e.column_name
)
UNION ALL
SELECT
    c.table_schema,
    c.table_name,
    c.column_name,
    'NEW_SOURCE_OR_STAGING_COLUMN'::text AS status
FROM information_schema.columns AS c
WHERE c.table_schema = 'stg'
  AND c.table_name IN ('stg_applicants', 'stg_scholarships')
  AND c.column_name NOT IN (
      SELECT e.column_name
      FROM staging_expectations AS e
      WHERE c.table_name = 'stg_' || e.table_name
  )
ORDER BY table_name, column_name;
