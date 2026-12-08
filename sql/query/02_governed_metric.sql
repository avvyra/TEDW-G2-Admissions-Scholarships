\set ON_ERROR_STOP on

-- One governed metric: accepted applications.
-- Definition: mart.fct_application row whose is_accepted = true.
-- Any future grant on this view must still honor the caller's fact table policies.
CREATE OR REPLACE VIEW mart.v_governed_accepted_applications
WITH (security_invoker = true) AS
SELECT
    a.application_key,
    a.applicant_id,
    a.intake_year,
    a.program_key,
    a.is_accepted,
    CASE WHEN a.is_accepted THEN 1 ELSE 0 END AS accepted_application_count
FROM mart.fct_application AS a
WHERE a.is_accepted;
