-- Criterion 4.1: Baseline execution plan BEFORE physical tuning (no secondary indexes or summary views)
-- Business Question Q2: Which feeder schools convert best (enrolled divided by applicants)?
\set ON_ERROR_STOP on

-- Ensure no tuning objects exist yet so reruns are reproducible
DROP MATERIALIZED VIEW IF EXISTS mart.mv_feeder_school_conversion;
DROP INDEX IF EXISTS mart.idx_fct_application_profile_covering;
DROP INDEX IF EXISTS mart.idx_fct_application_program_intake;

ANALYZE mart.fct_application;
ANALYZE mart.dim_applicant_profile;
ANALYZE mart.dim_feeder_school;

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
