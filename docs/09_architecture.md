# Group 2 | Admissions and Scholarships

[Star schema sent to Group 1](group2_star_schema_reviewed.png). The original review figure records the pre-critique state. The model below incorporates the applied-date rule tested during closeout. The official working database was not migrated during that test.

## Scope and architecture decision

Admissions tracks applicants from application through enrollment; Scholarships records a scholar’s grant standing each term. We report on applicants who have not enrolled as well as those who have. Grades, payments and individual scholarship transactions are outside this mart.

**Decision: use a Kimball dimensional mart.** The class already supplies conformed program, college, date, term and student dimensions. An applicant can reach five milestones over several loads. Keeping one accumulating row makes the funnel countable with one scan and allows the interval between any two milestones to be calculated without pairing event rows. Scholarship standing belongs in a separate term snapshot: if an applicant had two scholarship terms, adding both to the application fact would count the application twice. Reuse the supplied dimension keys without renumbering them.

We considered an Inmon-style normalized integration layer feeding reporting marts. It would be useful if multiple systems supplied conflicting admissions histories; here it would introduce an additional model and load before answering the same five questions. The accumulating snapshot sacrifices a complete history of prior application states: it answers where an applicant stands after a load, not what the office knew on every prior day. Keep batch audit evidence rather than advertising historical as-of reporting. Never join the two facts directly for a headcount.

## Grain and keys

- `mart.fct_application`: one row per cleaned applicant ID, updated in place. Bigint `application_key` PK; `UNIQUE (applicant_id)`. `intake_year` is descriptive, not a grain component; this is not a cross-intake unique-person count. The admissions ID is a traceable identifier, not a student key.
- `mart.fct_scholarship`: one row per cleaned student business ID per normalized academic term. Bigint `scholarship_fact_key` PK; `UNIQUE (student_id, term_key)`. Keep cleaned `student_id` for this grain constraint and `scholarship_id` for traceability. A Type 2 key alone does not enforce business grain. Every column in a business-grain constraint is non-null.

## Star diagram

`fct_*` and the profile/school dimensions belong to `mart`; date, term, student, program and college belong to `shared`. The five date relationships are roles of **one physical dimension**. Optionality is on the fact's milestone reference; the pre-enrollment student reference instead uses the supplied -1 row.

```mermaid
erDiagram
    DIM_DATE ||--o{ FCT_APPLICATION : applied_date_key
    DIM_DATE |o..o{ FCT_APPLICATION : exam_date_key
    DIM_DATE |o..o{ FCT_APPLICATION : result_date_key
    DIM_DATE |o..o{ FCT_APPLICATION : confirmed_date_key
    DIM_DATE |o..o{ FCT_APPLICATION : enrolled_date_key
    DIM_COLLEGE ||--o{ DIM_PROGRAM : college_key
    DIM_PROGRAM ||..o{ FCT_APPLICATION : program_key
    DIM_STUDENT ||--o{ FCT_APPLICATION : student_key
    DIM_FEEDER_SCHOOL ||--o{ DIM_APPLICANT_PROFILE : feeder_school_key
    DIM_APPLICANT_PROFILE ||--o{ FCT_APPLICATION : applicant_profile_key
    DIM_STUDENT ||--o{ FCT_SCHOLARSHIP : student_key
    DIM_TERM ||--o{ FCT_SCHOLARSHIP : term_key
    FCT_APPLICATION {
        bigint application_key PK
        text applicant_id UK
        smallint intake_year
        smallint exam_score
        text result_status
    }
    FCT_SCHOLARSHIP {
        bigint scholarship_fact_key PK
        text student_id
        text scholarship_id UK
        text grant_type
        numeric grant_percent
        text status
    }
```

## ETL lookup contract

Resolve required references to **exactly one** row. Reject unresolved or ambiguous lookups with the raw row and reason rather than dropping rows through inner joins. Preserve raw strings in staging. Match exact duplicates before classifying bad records; review conflicting records at the same business grain separately.

| Fact reference | Source and matching rule | Absent / invalid |
|---|---|---|
| Application `program_key` (applied program) | `upper(trim(applied_program))` to `shared.dim_program.program_code` case-insensitively; derive college from that program's `college_key` | Reject missing/unknown; do not use student's current program |
| Application date keys | Parse `applied_on`, `exam_on`, `result_on`, `confirmed_on`, `enrolled_on` using profiled formats, then match each to `dim_date.full_date`. Return its actual `date_key`. | Require applied date; blank later milestones → NULL. Reject malformed/unmapped populated dates and result before exam. |
| Application `student_key` | Trim and uppercase `student_id`; enrolled applicants must match `^S[0-9]{7}$` and one `dim_student` version on `enrolled_on` | Not enrolled and no ID → -1. Enrolled but missing/unmatched ID → reject. Flag ID without enrollment for review; do not infer enrollment. |
| Application `applicant_profile_key` | Canonicalize `feeder_school` via reviewed alias map to `dim_feeder_school.feeder_school_key`; band the validated integer `exam_score`; find/create unique `(feeder_school_key, score_band)` in `dim_applicant_profile` | Unknown school → reject pending mapping. Blank score → `NOT_YET_SCORED`; nonblank outside integer 1–100 → reject. Proposed descriptive bands: 1–59, 60–79, 80–100; not admissions thresholds. |
| Scholarship `term_key` | Map observed `academic_term` spellings explicitly to `dim_term.term_code`, then take `term_key` | Reject absent/unmapped term; -1 would conceal a missing grain component |
| Scholarship `student_key` | Normalize and validate ID as above. Use `dim_term.start_date` as the agreed term reference day (design convention, not an award timestamp). Match the student version on that day. | Reject if term has no start date or match count is not one |

For both student lookups use `student_id = cleaned_id AND valid_from <= reference_day AND reference_day < valid_to`, **not** `is_current`. For dates, calculate elapsed calendar days by subtracting actual dates, not integer date keys. Store or expose `days_applied_to_exam`, `days_exam_to_result`, `days_result_to_confirmed`, `days_confirmed_to_enrolled`; return NULL when either endpoint is missing. Derive `is_accepted` from `result = 'ACCEPTED'` and `is_enrolled` from a populated enrollment milestone (both are boolean). A valid admissions decision of `REJECTED` is not an ETL reject.

## Attribute change policy

| Attribute | Treatment | Reason |
|---|---|---|
| Local school canonical name | Type 1 correction; stable school key | Typo fixes must not split a feeder school's denominator |
| Profile feeder school key; exam score band | Immutable combination; insert/reuse another profile and repoint the accumulating fact | Never relabel other applicants when one applicant's score arrives |
| Shared student program; year level | Supplied Type 2 | Resolve history at the relevant date, including students who shifted |
| Shared student name; program/college labels; term/calendar descriptions | Consume supplied values as-is; no local versioning or writes | Shared dimension owner controls corrections; do not create competing keys |
| Fact score, result and milestones | Update the existing snapshot (not dimension SCD attributes) | New milestones advance the same applicant |

To extend the profile, add the new attribute to the dimension, define a value for previously unobserved data, and extend the combination uniqueness and ETL lookup together. Keep the same `applicant_profile_key` FK column on the fact. Evidence after loading: show actual profile rows and one applicant before and after CDC; do not substitute this diagram for that evidence.

## Analytical acceptance criteria

1. Funnel by intake: count applications, exams, acceptances, confirmations and enrollments. Divide each stage by the preceding stage with `NULLIF(denominator,0)`; investigate out-of-order stage counts rather than masking them.
2. Feeder-school conversion: enrollments / applications by canonical school. Show both counts with the rate.
3. Average days between adjacent milestones: exclude incomplete pairs and report the eligible pair count for each average.
4. Rank applied programs within each intake by accepted applicants with `DENSE_RANK`; preserve ties.
5. Count `ACTIVE` scholar-term rows in `2025-2` by grant type. Compare the sum of detail counts with the grand total, not the sum of detail and subtotal rows together.

## Handoff

The completed initial load, change batch and no-change rerun are recorded in [the closeout index](../evidence/closeout/README.md). Following Group 1's review, a blank applied date is rejected in cleaning, and new fact tables require `applied_date_key`. Later milestones remain nullable; use left joins to keep applicants without those milestones. For existing deployments, `sql/steward/06_require_applied_date.sql` is a separate migration; do not replay source files to apply it.
