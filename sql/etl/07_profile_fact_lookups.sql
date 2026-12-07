\set ON_ERROR_STOP on
-- Read-only preflight for shared program/date/student keys and local applicant-profile keys.
-- Empty detail results indicate successful lookups; missing_applied_dates should be zero.

-- Applicant programs must resolve to the shared dimension.
SELECT a.applicant_id, a.program_code
FROM int.int_applicants_clean AS a
WHERE NOT EXISTS (
    SELECT 1
    FROM shared.dim_program AS p
    WHERE p.program_code = a.program_code
);

-- Every populated milestone date must exist in the shared date dimension.
WITH milestone_dates AS (
    SELECT a.applicant_id, m.milestone, m.date_value
    FROM int.int_applicants_clean AS a
    CROSS JOIN LATERAL (VALUES
        ('applied', a.applied_date),
        ('exam', a.exam_date),
        ('result', a.result_date),
        ('confirmed', a.confirmed_date),
        ('enrolled', a.enrolled_date)
    ) AS m(milestone, date_value)
)
SELECT m.applicant_id, m.milestone, m.date_value
FROM milestone_dates AS m
WHERE m.date_value IS NOT NULL
  AND NOT EXISTS (
      SELECT 1
      FROM shared.dim_date AS d
      WHERE d.full_date = m.date_value
  );

-- Applied date is expected for an application; inspect any missing values.
SELECT count(*) AS missing_applied_dates
FROM int.int_applicants_clean
WHERE applied_date IS NULL;

-- Every cleaned applicant should resolve to a local profile key.
WITH profile_values AS (
    SELECT
        a.applicant_id,
        a.feeder_school,
        CASE
            WHEN a.exam_score IS NULL THEN 'NOT_YET_SCORED'
            WHEN a.exam_score BETWEEN 1 AND 59 THEN '1-59'
            WHEN a.exam_score BETWEEN 60 AND 79 THEN '60-79'
            WHEN a.exam_score BETWEEN 80 AND 100 THEN '80-100'
        END AS score_band
    FROM int.int_applicants_clean AS a
)
SELECT p.applicant_id, p.feeder_school, p.score_band
FROM profile_values AS p
LEFT JOIN mart.dim_feeder_school AS s
    ON s.feeder_school_name = p.feeder_school
LEFT JOIN mart.dim_applicant_profile AS d
    ON d.feeder_school_key = s.feeder_school_key
   AND d.score_band = p.score_band
WHERE d.applicant_profile_key IS NULL;

-- Resolve enrolled applicants' Type 2 student keys as of enrollment.
SELECT a.applicant_id, a.student_id, a.enrolled_date,
       count(s.student_key) AS matching_student_rows
FROM int.int_applicants_clean AS a
LEFT JOIN shared.dim_student AS s
    ON s.student_id = a.student_id
   AND s.valid_from <= a.enrolled_date
   AND a.enrolled_date < s.valid_to
WHERE a.enrolled_date IS NOT NULL
GROUP BY a.applicant_id, a.student_id, a.enrolled_date
HAVING count(s.student_key) <> 1;

-- Proposed scholarship Type 2 lookup date: the term's start date.
SELECT f.scholarship_id, f.student_id, t.term_code, t.start_date,
       count(s.student_key) AS matching_student_rows
FROM int.int_scholarships_clean AS f
JOIN shared.dim_term AS t
    ON t.term_key = f.term_key
LEFT JOIN shared.dim_student AS s
    ON s.student_id = f.student_id
   AND s.valid_from <= t.start_date
   AND t.start_date < s.valid_to
GROUP BY f.scholarship_id, f.student_id, t.term_code, t.start_date
HAVING count(s.student_key) <> 1;