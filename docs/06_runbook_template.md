# Runbook (template, one page)

| Situation | What to do | Command or file |
|---|---|---|
| First load on a fresh laptop | Install PostgreSQL 16; create `tedw`; load shared and source files; run ETL files 00-08 in order; run query metric setup. | README setup and ETL commands |
| A new change file arrives | Record `watermark_before`; run file 02 once; stage and clean; run the CDC script. | `audit.etl_batch_log`, `sql/etl/09_load_incremental.sql` |
| A test fails or freshness alert fires | Stop, inspect verification output, rejects and the audit difference; correct loader rules, never edit supplied source. | `sql/etl/03_profile_quality.sql`, `sql/steward/01_source_checks.sql` |
| The CDC load failed | Facts, CDC rejects, audit and watermark from script 09 roll back together. Earlier committed preparation steps are separate. Correct the issue and rerun preparation and 09 against the same source. | README incremental steps; do not replay file 02 |
| Prove a no-change rerun | Repeat CDC preparation and loading with the same source. Expect zero candidates and unchanged watermark, fact count and metric totals. A fresh rebuild is a separate test. | README no-change CDC rerun |
| Take a backup | Stop writes and create a logical backup. | `pg_dump -F c -d tedw -f evidence/tedw_backup.dump` |
| Restore after a table is lost | Stop writes, restore into a new database, verify counts, then point apps to restored database. | `createdb tedw_restore`, `pg_restore -d tedw_restore evidence/tedw_backup.dump` |
| The source adds or renames a column | Run the schema-drift query and do not edit source. Update staging expectation and transformations before release. | `sql/steward/02_schema_drift_check.sql` |

**Who to call:** ETL Engineer owns loads and reruns; Data Steward owns tests/rejects; Data Architect owns model changes; Performance Tuner owns backup/recovery; Query Analyst owns metric/queries. Backup person: Data Steward.
