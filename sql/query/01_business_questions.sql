\set ON_ERROR_STOP on

-- Query Analyst: five admissions and scholarship business questions.

-- Q1: Intake funnel with ROLLUP subtotals and a grand total.
-- Detail rows are intake_year. The ROLLUP subtotal/grand-total rows have intake_year NULL.
WITH funnel AS (
    SELECT
        CASE WHEN GROUPING(a.intake_year) = 1 THEN NULL ELSE a.intake_year END AS intake_year,
        count(*) AS applied,
        count(*) FILTER (WHERE a.is_exam_taken) AS took_exam,
        count(*) FILTER (WHERE a.is_accepted) AS accepted,
        count(*) FILTER (WHERE a.is_confirmed) AS confirmed,
        count(*) FILTER (WHERE a.is_enrolled) AS enrolled
    FROM mart.fct_application AS a
    GROUP BY ROLLUP (a.intake_year)
)
SELECT
    COALESCE(intake_year::text, 'GRAND TOTAL') AS intake_year,
    applied,
    took_exam,
    accepted,
    confirmed,
    enrolled,
    round(took_exam * 100.0 / NULLIF(applied, 0), 2) AS exam_pct,
    round(accepted * 100.0 / NULLIF(took_exam, 0), 2) AS accepted_pct,
    round(confirmed * 100.0 / NULLIF(accepted, 0), 2) AS confirmed_pct,
    round(enrolled * 100.0 / NULLIF(confirmed, 0), 2) AS enrolled_pct
FROM funnel
ORDER BY intake_year IS NULL, intake_year;

-- Q1 subtotal check: stage detail totals equal the intake grand total.
WITH stage_totals AS (
    SELECT
        count(*) AS applied,
        count(*) FILTER (WHERE is_exam_taken) AS took_exam,
        count(*) FILTER (WHERE is_accepted) AS accepted,
        count(*) FILTER (WHERE is_confirmed) AS confirmed,
        count(*) FILTER (WHERE is_enrolled) AS enrolled
    FROM mart.fct_application
),
intake_totals AS (
    SELECT
        sum(applied) AS applied,
        sum(took_exam) AS took_exam,
        sum(accepted) AS accepted,
        sum(confirmed) AS confirmed,
        sum(enrolled) AS enrolled
    FROM (
        SELECT
            count(*) AS applied,
            count(*) FILTER (WHERE is_exam_taken) AS took_exam,
            count(*) FILTER (WHERE is_accepted) AS accepted,
            count(*) FILTER (WHERE is_confirmed) AS confirmed,
            count(*) FILTER (WHERE is_enrolled) AS enrolled
        FROM mart.fct_application
        GROUP BY intake_year
    ) AS detail
)
SELECT
    s.applied = i.applied AS applied_reconciles,
    s.took_exam = i.took_exam AS exam_reconciles,
    s.accepted = i.accepted AS accepted_reconciles,
    s.confirmed = i.confirmed AS confirmed_reconciles,
    s.enrolled = i.enrolled AS enrolled_reconciles
FROM stage_totals AS s
CROSS JOIN intake_totals AS i;

-- Q2: Feeder-school conversion, with counts and enrolled/application rate.
SELECT
    fs.feeder_school_name,
    count(*) AS applicants,
    count(*) FILTER (WHERE a.is_enrolled) AS enrolled,
    round(
        count(*) FILTER (WHERE a.is_enrolled) * 100.0 / NULLIF(count(*), 0),
        2
    ) AS enrollment_rate_pct
FROM mart.fct_application AS a
JOIN mart.dim_applicant_profile AS ap
  ON ap.applicant_profile_key = a.applicant_profile_key
JOIN mart.dim_feeder_school AS fs
  ON fs.feeder_school_key = ap.feeder_school_key
GROUP BY fs.feeder_school_name
ORDER BY enrollment_rate_pct DESC, applicants DESC, fs.feeder_school_name;

-- Q3: Average elapsed calendar days for completed adjacent milestones.
SELECT
    round(avg(days_applied_to_exam), 2) AS avg_applied_to_exam,
    count(days_applied_to_exam) AS applied_to_exam_pairs,
    round(avg(days_exam_to_result), 2) AS avg_exam_to_result,
    count(days_exam_to_result) AS exam_to_result_pairs,
    round(avg(days_result_to_confirmed), 2) AS avg_result_to_confirmed,
    count(days_result_to_confirmed) AS result_to_confirmed_pairs,
    round(avg(days_confirmed_to_enrolled), 2) AS avg_confirmed_to_enrolled,
    count(days_confirmed_to_enrolled) AS confirmed_to_enrolled_pairs
FROM mart.fct_application;

-- Q4: Rank programs by accepted applicants within each intake year.
WITH accepted_by_program AS (
    SELECT
        a.intake_year,
        p.program_code,
        p.program_name,
        count(*) AS accepted_applicants
    FROM mart.fct_application AS a
    JOIN shared.dim_program AS p
      ON p.program_key = a.program_key
    WHERE a.is_accepted
    GROUP BY a.intake_year, p.program_code, p.program_name
),
ranked AS (
    SELECT *,
           dense_rank() OVER (
               PARTITION BY intake_year
               ORDER BY accepted_applicants DESC
           ) AS accepted_rank
    FROM accepted_by_program
)
SELECT intake_year, accepted_rank, program_code, program_name, accepted_applicants
FROM ranked
ORDER BY intake_year, accepted_rank, program_code;

-- Q5: Active scholars in 2025-2, grouped by grant type.
SELECT
    grant_type,
    count(*) AS active_scholars
FROM mart.fct_scholarship AS s
JOIN shared.dim_term AS t
  ON t.term_key = s.term_key
WHERE t.term_code = '2025-2'
  AND s.status = 'ACTIVE'
GROUP BY grant_type
ORDER BY grant_type;
