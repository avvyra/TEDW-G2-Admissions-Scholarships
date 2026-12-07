# Runbook (template, one page)

| Situation | What to do | Command or file |
|---|---|---|
| First load on a fresh laptop | Install PostgreSQL 16; create `tedw`; load shared and source files; run ETL files 00-08 in order; run query metric setup. | README setup and ETL commands |
| A new change file arrives | Record `watermark_before`; run file 02 once; stage and clean; run the CDC script. | `audit.etl_batch_log`, `sql/etl/09_load_incremental.sql` |
| A test fails or freshness alert fires | Stop promotion, inspect `audit.test_results`, rejects, batch difference and freshness; fix cleaning rules only, never source. | `sql/etl/03_profile_quality.sql`, `sql/steward/01_source_checks.sql` |
| The load stopped halfway | Transactions roll back. Re-run staging, cleaning and load scripts; compare batch totals. | ETL scripts 01-08 and 09 |
| Run the whole load again safely | Reset source 01, truncate/rebuild staging and marts, load 00-08 again. | README rerun commands |
| Take a backup | Stop writes and create a logical backup. | `pg_dump -F c -d tedw -f evidence/tedw_backup.dump` |
| Restore after a table is lost | Stop writes, restore into a new database, verify counts, then point apps to restored database. | `createdb tedw_restore`, `pg_restore -d tedw_restore evidence/tedw_backup.dump` |
| The source adds or renames a column | Run the schema-drift query and do not edit source. Update staging expectation and transformations before release. | `sql/steward/02_schema_drift_check.sql` |

**Who to call:** ETL Engineer owns loads and reruns; Data Steward owns tests/rejects; Data Architect owns model changes; Performance Tuner owns backup/recovery; Query Analyst owns metric/queries. Backup person: Data Steward.
