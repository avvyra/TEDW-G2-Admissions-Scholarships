# TEDW office pack: Admissions and scholarships

CSELEC1C Data Warehousing · Course Project: Thomasian Enterprise Data Warehouse · assigned to **Project Group 2**

Everything your group needs to build this office's data mart is in this folder. Make a new GitHub repository
for your group, copy this folder into it, and work there. The data is practice data made for this course.
It is not real student data.

## Final project evidence

- [Architecture and reviewed star schema](docs/09_architecture.md)
- [Official CDC run, no-change rerun and closeout checks](evidence/closeout/README.md)
- [Independent fresh-laptop rebuild transcript](evidence/07_fresh_rebuild.txt) and [final terminal screenshot](evidence/07_fresh_rebuild_pass.jpg). Chester tested commit `71f84ee` on the initial dataset. [PowerShell helper](tools/TEDW-Fresh-Rebuild.ps1).
- [Query, RLS and recovery evidence](evidence/final_verification/) and [benchmark plans](evidence/04_performance_tuning.txt)

The official change batch has already been applied to the team's working database. Follow the setup commands below only for a separate rebuild, not to replay file 02 on the completed warehouse.

## What you are given, and what you build

| Given | Where |
|---|---|
| The shared dimensions every mart uses, already loaded with data | `shared/01_shared_dimensions.sql` |
| Your office's raw source data (SQL for `psql`, and the same rows as CSV) | `source/01_admissions_source.sql`, `source/csv/` |
| A change batch that arrives after your first load | `source/02_admissions_changes.sql` |
| What each source column means and what counts as valid | `docs/00_source_data_dictionary.md` |
| The class standards every group follows | `docs/01_team_contract.md` |
| The bus matrix to fill in your row | `docs/02_bus_matrix.md` |
| What to put in your PDF, criterion by criterion | `docs/03_evidence_checklist.md` |
| Optional dashboard tool guidance (no dashboard is included) | `docs/04_dashboard_quick_start.md` |
| Templates | `docs/05_lineage_template.md`, `docs/06_runbook_template.md`, `docs/07_peer_evaluation_form.md` |
| The words used in the project, in plain terms | `docs/08_glossary.md` |

There is **no pre-made mart**. Staging, cleaning, the fact and your own dimensions, the tests, the loads,
the queries, the governed metric, security and the runbook are your work. Reuse the patterns you built in the
Campus Store case study.

## Set up (10 minutes)

You need PostgreSQL 16 with `psql`. In a terminal, inside this folder (not inside `psql`):

```
createdb tedw
psql -d tedw -f shared/01_shared_dimensions.sql
psql -d tedw -f source/01_admissions_source.sql
psql -d tedw
```

Each file prints row counts when it finishes. To start over, use a new disposable database or container; do not drop the team's working `tedw`.

**Rules for the source.** Schema `src` is the office's system. Read from it, never edit it by hand. Only the
numbered files change it. Run each of them **once**, in order.

**Rules for the shared dimensions.** Schema `shared` is the same for all six groups. Use its keys in your fact.
Do not change its keys or codes. If you think something in it is wrong, tell your teacher.

## ETL Engineer: initial full build

Run these commands from the repository root, after completing the database and source setup above. This builds the initial mart from source file 01.

```powershell
psql -P pager=off -d tedw -f sql\etl\00_audit_log.sql
psql -P pager=off -d tedw -f sql\etl\01_staging.sql
psql -P pager=off -d tedw -f sql\etl\02_deduplicate.sql
psql -P pager=off -d tedw -f sql\etl\03_profile_quality.sql
psql -P pager=off -d tedw -f sql\etl\04_clean_applicants.sql
psql -P pager=off -d tedw -f sql\etl\05_clean_scholarships.sql
psql -P pager=off -d tedw -f sql\etl\06_build_local_dimensions.sql
psql -P pager=off -d tedw -f sql\etl\07_profile_fact_lookups.sql
psql -P pager=off -d tedw -f sql\etl\08_load_initial_facts.sql
```

## What happens in the source, and when

| File | What happened | You use it for |
|---|---|---|
| `source/01_admissions_source.sql` | The first extract. Load date to use: **2026-06-07** | First full load, cleaning, tests, audit totals |
| `source/02_admissions_changes.sql` | Applicants of the 2026 intake who moved forward (exam taken, result released, slot confirmed: the same `applicant_id`, more dates filled in, newer `updated_at`), and new applicants. | Incremental (CDC) load. Write down your watermark **before** you run it |
| A third file, given in class on presentation day | The office's system is upgraded. You are not told what changes. | **Long Test 4**, taken by your group right after the presentations. It is not part of the project PDF |

## Your mart

**Fact table.** `fct_application`, an **accumulating snapshot**. Grain: **one row per applicant.** The row is updated as the applicant moves forward.

**Facts.** milestone dates `applied_date_key`, `exam_date_key`, `result_date_key`, `confirmed_date_key`, `enrolled_date_key` (empty until it happens), `exam_score`, the days between milestones, and 1 or 0 flags such as `is_accepted` and `is_enrolled`.

**Dimensions.** `dim_program` (the program applied for), `dim_date` (one role per milestone), `dim_student` (once the applicant enrolls), plus your own `dim_feeder_school` and a mini-dimension for the applicant profile. A small `fct_scholarship` (one row per scholar per term) answers the scholarship question.

This is the starting point, not the finished design. The star schema, the SCD type of each attribute and
the reasons are your group's work (Data Architect).

## Business questions

Your mart must answer five questions. Start from these. You may replace up to two with your own.

| # | Question |
|---|---|
| Q1 | For each intake year: how many applied, took the exam, were accepted, confirmed and enrolled, and what is the conversion rate at each step? |
| Q2 | Which feeder schools convert best (enrolled divided by applicants)? |
| Q3 | How many days pass on average between each pair of milestones? |
| Q4 | Rank the programs by number of accepted applicants in each intake year. |
| Q5 | How many scholars kept their grant in 2025-2, per grant type? |

At least one answer must use `ROLLUP` or `CUBE` with subtotals checked against the grand total, and at least
one must use a window function.

## Your deep-dive topic

**A mini-dimension for the applicant profile, ready for new attributes.** Move the profile attributes that would bloat the applicant row (exam score band, feeder school) into a mini-dimension, built so that one more profile attribute can be added later without touching the fact table. Show the fact row of one applicant before and after file 02: the row count does not grow, the milestone dates fill in.

The deep dive is graded inside the rubric criterion it belongs to. `docs/03_evidence_checklist.md` says where.

## Row-level security for this mart

One policy is enough: a college dean role that sees only the applicants to programs of that college. Test it by connecting as that role.

## How you know your numbers are right

You are not given the expected totals. Your proof is your own audit query: source rows = loaded rows
+ rejected rows + duplicates removed, and every difference is explained. Run it after every load.
Your teacher has the expected counts for each step and will compare.

## Files in `source/csv/`

- `applicants.csv`
- `applicants_changes.csv`
- `scholarships.csv`

The CSV files hold the same rows as the SQL files. Use them if your group loads with dbt or Python.
An empty value in a CSV arrives as `NULL` in the database.

## Query Analyst build

From the repository root, after the initial fact load succeeds, create the governed
metric view and run the analytical questions:

```powershell
psql -P pager=off -d tedw -f sql\query\02_governed_metric.sql
psql -P pager=off -d tedw -f sql\query\01_business_questions.sql
psql -P pager=off -d tedw -f sql\query\03_governed_metric_examples.sql
```

The accepted-application count is governed by
`mart.v_governed_accepted_applications`. It is defined once in that view and reused
by all metric queries. Q1 uses `ROLLUP` and Q4 uses `DENSE_RANK` as a window function.

## Incremental change-batch load

Write down the applicants watermark before running file 02:

```powershell
psql -P pager=off -d tedw -c "SELECT feed_name, watermark_after FROM audit.etl_batch_log WHERE feed_name='applicants' ORDER BY batch_id DESC LIMIT 1;"
# Apply this source file ONCE, after saving the initial fact counts and AP20260035.
psql -X -v ON_ERROR_STOP=1 -P pager=off -d tedw -f source\02_admissions_changes.sql
psql -P pager=off -d tedw -f sql\etl\01_staging.sql
psql -P pager=off -d tedw -f sql\etl\02_deduplicate.sql
psql -X -v ON_ERROR_STOP=1 -P pager=off -d tedw -f sql\etl\04_clean_applicants.sql
psql -X -v ON_ERROR_STOP=1 -P pager=off -d tedw -f sql\etl\06_build_local_dimensions.sql
psql -X -v ON_ERROR_STOP=1 -P pager=off -d tedw -f sql\etl\07_profile_fact_lookups.sql
psql -X -v ON_ERROR_STOP=1 -P pager=off -d tedw -f sql\etl\09_load_incremental.sql
```

Run one command at a time and stop at the first error. File 02 changes applicants
only. Save the new watermark, candidate dispositions, fact count and `AP20260035`
from the same database. Use `rej.applicant_cdc` for CDC rejects by batch; the
full-source cleaning script refreshes a separate `rej.applicants` table.

For the **no-change CDC rerun**, repeat staging, deduplication, applicant cleaning,
local dimensions, lookup profiling, and the CDC loader from the commands above.
**Do not run either source file or the initial fact loader again.** Expect zero
candidates, an unchanged watermark, and unchanged fact and business totals. To
prove a clean rebuild separately, start with a fresh disposable database.

## Schema-change and security checks

```powershell
psql -P pager=off -d tedw -f sql\steward\02_schema_drift_check.sql
psql -P pager=off -d tedw -f sql\steward\03_row_level_security.sql
# Smoke test only; the graded evidence uses a separate login below.
psql -P pager=off -d tedw -c "SET ROLE college_dean_ccs; SELECT count(*) FROM mart.fct_application;"
```

The schema-drift query compares `src` and `stg` columns to the table contract so a
new or missing source column is visible during the presentation-day schema change.
Inspect it before loading and stop if it reports a mismatch.

For graded RLS evidence, use a disposable database. As admin, create a test login
with `CREATE ROLE tedw_ccs_dean_test LOGIN IN ROLE college_dean_ccs;` and set its
password interactively with `\password tedw_ccs_dean_test` if your server requires
password authentication. Do not save credentials to Git. Run the same query as
fact owner and in a separate connection as that login, then check another college:

```sql
SELECT c.college_code, count(*) AS applicants
FROM mart.fct_application a JOIN shared.dim_program p USING (program_key)
JOIN shared.dim_college c USING (college_key)
GROUP BY c.college_code ORDER BY c.college_code;
-- Run as the dean; a count of zero is required.
SELECT count(*) AS non_ccs_applicants
FROM mart.fct_application a JOIN shared.dim_program p USING (program_key)
JOIN shared.dim_college c USING (college_key) WHERE c.college_code <> 'CCS';
```

The dean group has no access to source, staging, rejects, or the governed view.
Any future grant on the view still uses the caller's fact privileges and RLS.

## Fresh-laptop rebuild (start from an empty instance)

Do not delete an existing `tedw` to follow this example. Use a clean local
PostgreSQL 16 instance, or a disposable database and substitute its name in all commands.

```powershell
createdb tedw
psql -P pager=off -d tedw -f shared\01_shared_dimensions.sql
psql -P pager=off -d tedw -f source\01_admissions_source.sql
# Run sql/etl/00_audit_log.sql through sql/etl/08_load_initial_facts.sql in numeric order.
# Run sql/query/02_governed_metric.sql, sql/query/01_business_questions.sql,
# and sql/query/03_governed_metric_examples.sql.
```


