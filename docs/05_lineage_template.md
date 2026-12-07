# Lineage (template)

Draw how data flows from the source files to your metric view (and to the dashboard, if you build one). One diagram. A Mermaid diagram in this file is enough.

```mermaid
flowchart LR
    A[source/01_admissions_source.sql and source/02_admissions_changes.sql] --> B[src.applicants and src.scholarships]
    B --> C[stg.stg_applicants and stg.stg_scholarships]
    C --> T[sql/etl/02_deduplicate.sql and 03_profile_quality.sql]
    T --> D[int.* cleaned views]
    T --> R[rej.applicants and rej.scholarships]
    D --> E[mart.fct_application and mart.fct_scholarship]
    S[shared dimensions] --> E
    L[mart.dim_feeder_school and mart.dim_applicant_profile] --> E
    E --> F[mart.v_governed_accepted_applications]
    F --> G[sql/query analytical SQL and optional dashboard]
    W[audit.etl_batch_log watermark] --> E
    T --> Q[audit.test_results]
```

Replace the boxes with your real table and file names. Mark where the tests run and where the watermark is kept.
