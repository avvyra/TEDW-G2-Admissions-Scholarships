# Initial load verification — Alea, Data Architect / Data Steward

This records the initial file 01 load from merged commit `7a56ac0` on local PostgreSQL 16.15 (`tedw-pg16`, database `tedw`). Source file 02 was not applied. The raw build log is `evidence/03_initial_build_log.txt`. The more focused report for the PDF is `evidence/04_steward_initial_verification.txt`, produced by `sql/steward/02_verify_initial_load.sql` after rerunning raw staging alone. The verification uses temporary test results and does not write to the facts.

| Checklist | Result | Why it matters |
|---|---|---|
| 3.1 Staging | 638 applicant and 173 scholarship rows in both source and staging. Staging rerun gave the same counts; row-for-row comparison also passed, including duplicate copies. | Nothing was filtered out or doubled during staging. |
| 3.2 Cleaning | Among accepted applicants, 88 school names and 16 program codes changed; 146 applicants had at least one date whose representation changed. Among accepted scholarships, 23 term labels and 9 student IDs changed. See the query/output for all measured rules. Counts can overlap. | The affected-row counts explain what the normalization did. |
| 3.3–3.5 Facts, audit and tests | Applicants `638 = 605 loaded + 19 rejected + 14 exact extra copies`. Scholarships `173 = 173 loaded + 0 rejected + 0 duplicates`. Both audit differences are zero. Eleven independent checks passed across completeness, validity, uniqueness and freshness. | Both inputs reconcile, and the loaded facts use resolvable keys at their intended grains. |
| 3.6 Rejects | 5 invalid exam scores, 8 results dated before exams, 6 unknown/missing programs. One example per reason is shown without applicant names. | These are data-quality rejects, not valid admissions decisions of `REJECTED`. |
| 2.6 Mini-dimension | 12 feeder schools and 46 profile combinations; sample rows shown in the report. | A profile holds the combination of a school and a score band. |
| 7.1 Integration | The shared student, applied program and college joins return all 605 application rows, including 120 enrolled applicants. | The joins retain the application grain and classify college by applied program. |

## Hold point before the change batch

- Applicant watermark: `2026-06-06 17:33:37` (audit batch 1).
- Local fact row `AP20260035`: `application_key = 556`, exam date `20260529`, result date and status both NULL. Compare with this same database after CDC; the surrogate key should not change.
- Wait for ETL's incremental loader before applying file 02. Capture the post-change audit and the same row, then rerun the incremental loader without reapplying the source file. The staging rerun above is **not** the CDC rerun required by the checklist.
- The required applied-date test passed on this data. The merged table definition still permits NULL in `applied_date_key`; agree with ETL on enforcing the rule in both cleaning and DDL. No schema fix was made as part of this verification.
- The dean-role test, final metric lineage, recovery drill and PDF assembly are separate work. This document does not claim those are done.
