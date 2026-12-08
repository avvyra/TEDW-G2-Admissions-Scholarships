# Runbook — Admissions and Scholarships

| Situation | What to do | Command or file |
|---|---|---|
| First load on a fresh laptop | Install PostgreSQL 16; create `tedw`; load shared and source files; run ETL files 00-08 in order; run query metric setup. | README setup and ETL commands |
| A new change file arrives | Record `watermark_before`; run file 02 once; stage and clean; run the CDC script. | `audit.etl_batch_log`, `sql/etl/09_load_incremental.sql` |
| A test fails or freshness alert fires | Stop, inspect verification output, rejects and the audit difference; correct loader rules, never edit supplied source. | `sql/etl/03_profile_quality.sql`, `sql/steward/01_source_checks.sql` |
| The CDC load failed | Facts, CDC rejects, audit and watermark from script 09 roll back together. Earlier committed preparation steps are separate. Correct the issue and rerun preparation and 09 against the same source. | README incremental steps; do not replay file 02 |
| Prove a no-change rerun | Repeat CDC preparation and loading with the same source. Expect zero candidates and unchanged watermark, fact count and metric totals. A fresh rebuild is a separate test. | README no-change CDC rerun |
| Take a backup | Use a private path outside the repo. Save pre-backup verification output and record dump size and elapsed time. | `pg_dump -Fc -d tedw -f tedw_backup.dump`; inspect with `pg_restore -l tedw_backup.dump` |
| Restore after a table is lost | Restore into an empty disposable database, never over working `tedw`. Stop on error. Rerun the verification SQL and compare facts, governed metric, watermark and full-fact hashes. Do not promote a mismatched restore. | `createdb tedw_restore`; `pg_restore --exit-on-error -d tedw_restore tedw_backup.dump`; `sql/steward/04_verify_recovery.sql` |
| Restore permissions | On a new server, provision the required group roles before restoring any backup containing grants. Retest the owner and dean from separate connections before giving access. | `sql/steward/03_row_level_security.sql` and `05_verify_dean_access.sql` |
| The source adds or renames a column | Run the schema-drift query and do not edit source. Update staging expectation and transformations before release. | `sql/steward/02_schema_drift_check.sql` |

**Who to call:** ETL Engineer owns loads and reruns; Data Steward owns tests/rejects; Data Architect owns model changes; Performance Tuner owns backup/recovery; Query Analyst owns metric/queries. Backup person: Data Steward.
