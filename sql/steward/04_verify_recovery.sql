\set ON_ERROR_STOP on
-- Run as owner before backup and after restore. This does not modify the database.
SELECT (SELECT count(*) FROM mart.fct_application) AS application_facts,
       (SELECT count(*) FROM mart.fct_scholarship) AS scholarship_facts,
       (SELECT coalesce(sum(accepted_application_count), 0)
        FROM mart.v_governed_accepted_applications) AS governed_accepted_applications,
       (SELECT count(*) FROM mart.fct_application WHERE is_enrolled) AS enrolled_applicants,
       (SELECT watermark_after FROM audit.etl_batch_log WHERE feed_name='applicants'
        ORDER BY batch_id DESC LIMIT 1) AS applicant_watermark;

-- Including all columns detects changed fact rows even if totals still match.
SELECT 'application facts' AS object, encode(sha256(convert_to(
       coalesce(string_agg(to_jsonb(a)::text, E'\n' ORDER BY applicant_id), ''), 'UTF8')), 'hex') AS sha256
FROM mart.fct_application a
UNION ALL
SELECT 'scholarship facts', encode(sha256(convert_to(
       coalesce(string_agg(to_jsonb(f)::text, E'\n' ORDER BY student_id, term_key), ''), 'UTF8')), 'hex')
FROM mart.fct_scholarship f
ORDER BY object;
