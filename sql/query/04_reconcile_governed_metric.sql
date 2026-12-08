\set ON_ERROR_STOP on
-- Compare a total from the governed view to the sum of intake-level results.
WITH total AS (
    SELECT coalesce(sum(accepted_application_count), 0) AS accepted
    FROM mart.v_governed_accepted_applications
), intake_totals AS (
    SELECT intake_year, sum(accepted_application_count) AS accepted
    FROM mart.v_governed_accepted_applications
    GROUP BY intake_year
), detail AS (
    SELECT coalesce(sum(accepted), 0) AS accepted FROM intake_totals
)
SELECT total.accepted AS overall, detail.accepted AS sum_by_intake,
       total.accepted = detail.accepted AS totals_match
FROM total CROSS JOIN detail;
