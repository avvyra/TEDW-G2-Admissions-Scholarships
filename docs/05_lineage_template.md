# Lineage: accepted applications

```mermaid
flowchart LR
    base["source/01_admissions_source.sql"] --> raw["src.applicants"]
    delta["source/02_admissions_changes.sql; once"] --> raw
    raw --> stage["stg.stg_applicants; raw text"]
    stage --> dedup["int.int_applicants_dedup; exact copies removed"]
    dedup --> normalized["int.int_applicants_normalized"]
    normalized --> clean["int.int_applicants_clean"]
    normalized --> rejects["rej.applicants; raw rows + reasons"]
    clean --> full["08_load_initial_facts.sql"]
    clean --> cdc["09_load_incremental.sql"]
    stage --> cdc
    audit["audit.etl_batch_log; prior watermark"] --> cdc
    cdc --> cdcRejects["rej.applicant_cdc; batch + raw row + reasons"]
    full --> fact["mart.fct_application; one row per applicant"]
    cdc --> fact
    cdc --> batch["audit.etl_batch_log; counts + new watermark"]
    dims["Shared program, date and student; local applicant profile"] --> fact
    fact --> metric["mart.v_governed_accepted_applications"]
    metric --> outputs["03_governed_metric_examples.sql and 04_reconcile_governed_metric.sql"]
```

The cleaning view trims and uppercases `src.applicants.result`. The fact stores the normalized value as `result_status` and derives `is_accepted` from `result_status = 'ACCEPTED'`, with no result treated as false. The governed view includes only accepted application facts. Summing its `accepted_application_count` gives the accepted-applications metric. The SQL examples read the same view for the overall and intake-level totals. Post-file-02 evidence: 193 (2025) + 67 (2026) = 260.

This diagram traces the accepted-applications metric, so it does not show the independent scholarship fact. Initial completeness, uniqueness, validity and freshness checks are in `sql/steward/02_verify_initial_load.sql`; loader audit counts and watermarks are stored in `audit.etl_batch_log`.
