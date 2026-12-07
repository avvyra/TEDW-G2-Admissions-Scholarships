\set ON_ERROR_STOP on
-- Normalizes and validates scholarship rows, retaining rejected source rows with their reasons.
-- Reports freshness separately, stale data is flagged first and should not automatically rejected!!

BEGIN;

CREATE SCHEMA IF NOT EXISTS int;
CREATE SCHEMA IF NOT EXISTS rej;

CREATE OR REPLACE VIEW int.int_scholarships_dedup AS
SELECT DISTINCT *
FROM stg.stg_scholarships;

CREATE OR REPLACE VIEW int.int_scholarships_normalized AS
WITH raw_rows AS (
    SELECT
        s.*,
        to_jsonb(s) AS source_row,
        NULLIF(upper(btrim(s.student_id)), '') AS student_id_clean,
        CASE lower(regexp_replace(btrim(s.academic_term), '\s+', ' ', 'g'))
            WHEN '2025-1' THEN '2025-1'
            WHEN '1st semester 2025-2026' THEN '2025-1'
            WHEN '2025-2026 1st sem' THEN '2025-1'
            WHEN 'ay2025-26 s1' THEN '2025-1'
            WHEN '2025-2' THEN '2025-2'
            WHEN '2nd semester 2025-2026' THEN '2025-2'
            WHEN '2025-2026 2nd sem' THEN '2025-2'
            WHEN 'ay2025-26 s2' THEN '2025-2'
        END AS term_code,
        NULLIF(upper(btrim(s.grant_type)), '') AS grant_type_clean,
        CASE
            WHEN btrim(s.grant_percent) ~ '^[+-]?[0-9]+([.][0-9]+)?$'
                THEN btrim(s.grant_percent)::numeric
        END AS grant_percent_clean,
        NULLIF(upper(btrim(s.status)), '') AS status_clean
    FROM int.int_scholarships_dedup AS s
),
with_keys AS (
    SELECT r.*, t.term_key
    FROM raw_rows AS r
    LEFT JOIN shared.dim_term AS t
        ON t.term_code = r.term_code
)
SELECT
    source_row,
    NULLIF(btrim(scholarship_id), '') AS scholarship_id,
    student_id_clean AS student_id,
    term_code,
    term_key,
    grant_type_clean AS grant_type,
    grant_percent_clean AS grant_percent,
    status_clean AS status,
    btrim(updated_at)::timestamp AS updated_at
FROM with_keys;

CREATE OR REPLACE VIEW int.int_scholarship_issues AS
WITH duplicate_ids AS (
    SELECT scholarship_id
    FROM int.int_scholarships_normalized
    WHERE scholarship_id IS NOT NULL
    GROUP BY scholarship_id
    HAVING count(*) > 1
),
duplicate_student_terms AS (
    SELECT student_id, term_code
    FROM int.int_scholarships_normalized
    WHERE student_id IS NOT NULL
      AND term_code IS NOT NULL
    GROUP BY student_id, term_code
    HAVING count(*) > 1
),
assessed AS (
    SELECT
        n.*,
        array_remove(ARRAY[
            CASE WHEN n.scholarship_id IS NULL
                THEN 'MISSING_SCHOLARSHIP_ID' END,
            CASE
                WHEN n.student_id IS NULL
                  OR n.student_id !~ '^S[0-9]{7}$'
                  OR NOT EXISTS (
                      SELECT 1
                      FROM shared.dim_student AS s
                      WHERE s.student_id = n.student_id
                  )
                THEN 'INVALID_OR_UNKNOWN_STUDENT_ID'
            END,
            CASE WHEN n.term_code IS NULL OR n.term_key IS NULL
                THEN 'UNKNOWN_OR_MISSING_TERM' END,
            CASE WHEN n.grant_type IS NULL
                   OR n.grant_type NOT IN ('ACADEMIC', 'ATHLETIC', 'FINANCIAL')
                THEN 'INVALID_GRANT_TYPE' END,
            CASE WHEN n.grant_percent IS NULL
                THEN 'INVALID_GRANT_PERCENT' END,
            CASE WHEN n.status IS NULL OR n.status NOT IN ('ACTIVE', 'LOST')
                THEN 'INVALID_STATUS' END,
            CASE WHEN EXISTS (
                    SELECT 1 FROM duplicate_ids AS d
                    WHERE d.scholarship_id = n.scholarship_id
                )
                THEN 'DUPLICATE_SCHOLARSHIP_ID' END,
            CASE WHEN EXISTS (
                    SELECT 1 FROM duplicate_student_terms AS d
                    WHERE d.student_id = n.student_id
                      AND d.term_code = n.term_code
                )
                THEN 'DUPLICATE_STUDENT_TERM' END
        ], NULL::text) AS reasons
    FROM int.int_scholarships_normalized AS n
)
SELECT scholarship_id, source_row, reasons
FROM assessed
WHERE cardinality(reasons) > 0;

CREATE OR REPLACE VIEW int.int_scholarships_clean AS
SELECT n.*
FROM int.int_scholarships_normalized AS n
WHERE NOT EXISTS (
    SELECT 1
    FROM int.int_scholarship_issues AS i
    WHERE i.source_row = n.source_row
);

CREATE TABLE IF NOT EXISTS rej.scholarships (
    source_row jsonb PRIMARY KEY,
    scholarship_id text,
    reasons text[] NOT NULL
);

TRUNCATE TABLE rej.scholarships;

INSERT INTO rej.scholarships (source_row, scholarship_id, reasons)
SELECT source_row, scholarship_id, reasons
FROM int.int_scholarship_issues;

COMMIT;

WITH counts AS (
    SELECT
        (SELECT count(*) FROM stg.stg_scholarships) AS source_rows,
        (SELECT count(*) FROM int.int_scholarships_dedup) AS deduplicated_rows,
        (SELECT count(*) FROM int.int_scholarships_clean) AS loaded_rows,
        (SELECT count(*) FROM rej.scholarships) AS rejected_rows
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

SELECT reason, count(*) AS scholarship_rows_touched
FROM rej.scholarships AS r
CROSS JOIN LATERAL unnest(r.reasons) AS u(reason)
GROUP BY reason
ORDER BY reason;

WITH freshness AS (
    SELECT max(btrim(updated_at)::timestamp) AS latest_updated_at
    FROM stg.stg_scholarships
)
SELECT
    latest_updated_at,
    DATE '2026-06-07' - latest_updated_at::date AS age_days,
    latest_updated_at::date BETWEEN DATE '2026-05-31' AND DATE '2026-06-07'
        AS freshness_pass
FROM freshness;