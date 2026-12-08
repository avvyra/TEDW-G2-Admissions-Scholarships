\set ON_ERROR_STOP on

-- Example 1: governed accepted-application total.
SELECT sum(accepted_application_count) AS governed_accepted_applications
FROM mart.v_governed_accepted_applications;

-- Example 2: same governed metric, grouped by intake year.
SELECT
    intake_year,
    sum(accepted_application_count) AS governed_accepted_applications
FROM mart.v_governed_accepted_applications
GROUP BY intake_year
ORDER BY intake_year;
