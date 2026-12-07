-- Criterion 4.2: Physical tuning improvement and AFTER execution plan
\set ON_ERROR_STOP on

-- Improvement A: Covering B-tree index on the mini-dimension FK including funnel flags
-- Enables Index-Only Scans without touching the heap pages of mart.fct_application
CREATE INDEX IF NOT EXISTS idx_fct_application_profile_covering
    ON mart.fct_application (applicant_profile_key)
    INCLUDE (is_exam_taken, is_accepted, is_confirmed, is_enrolled);

-- Improvement B: Composite index for program + intake year analytical slices (Q1, Q4, Dean RLS)
CREATE INDEX IF NOT EXISTS idx_fct_application_program_intake
    ON mart.fct_application (program_key, intake_year)
    INCLUDE (is_exam_taken, is_accepted, is_confirmed, is_enrolled);

-- Improvement C: Pre-aggregated Materialized View for Feeder School Conversion (Q2)
DROP MATERIALIZED VIEW IF EXISTS mart.mv_feeder_school_conversion;
CREATE MATERIALIZED VIEW mart.mv_feeder_school_conversion AS
SELECT
    fs.feeder_school_name,
    COUNT(*) AS total_applicants,
    SUM(CASE WHEN f.is_exam_taken THEN 1 ELSE 0 END) AS exam_takers,
    SUM(CASE WHEN f.is_accepted THEN 1 ELSE 0 END) AS accepted_applicants,
    SUM(CASE WHEN f.is_confirmed THEN 1 ELSE 0 END) AS confirmed_applicants,
    SUM(CASE WHEN f.is_enrolled THEN 1 ELSE 0 END) AS enrolled_applicants,
    ROUND(
        100.0 * SUM(CASE WHEN f.is_enrolled THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0),
        2
    ) AS conversion_rate_pct
FROM mart.fct_application AS f
JOIN mart.dim_applicant_profile AS ap
    ON ap.applicant_profile_key = f.applicant_profile_key
JOIN mart.dim_feeder_school AS fs
    ON fs.feeder_school_key = ap.feeder_school_key
GROUP BY fs.feeder_school_name;

ANALYZE mart.fct_application;
ANALYZE mart.mv_feeder_school_conversion;

-- Plan 1 (After Index-Only Scan on base star schema):
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    fs.feeder_school_name,
    COUNT(*) AS total_applicants,
    SUM(CASE WHEN f.is_exam_taken THEN 1 ELSE 0 END) AS exam_takers,
    SUM(CASE WHEN f.is_accepted THEN 1 ELSE 0 END) AS accepted_applicants,
    SUM(CASE WHEN f.is_confirmed THEN 1 ELSE 0 END) AS confirmed_applicants,
    SUM(CASE WHEN f.is_enrolled THEN 1 ELSE 0 END) AS enrolled_applicants,
    ROUND(
        100.0 * SUM(CASE WHEN f.is_enrolled THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0),
        2
    ) AS conversion_rate_pct
FROM mart.fct_application AS f
JOIN mart.dim_applicant_profile AS ap
    ON ap.applicant_profile_key = f.applicant_profile_key
JOIN mart.dim_feeder_school AS fs
    ON fs.feeder_school_key = ap.feeder_school_key
GROUP BY fs.feeder_school_name
ORDER BY conversion_rate_pct DESC, total_applicants DESC;

-- Plan 2 (After Materialized View summary table):
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM mart.mv_feeder_school_conversion
ORDER BY conversion_rate_pct DESC, total_applicants DESC;
