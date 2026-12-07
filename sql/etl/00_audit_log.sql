\set ON_ERROR_STOP on
-- Creates a per-feed batch log; run after the shared setup creates schema audit.
-- The balance constraint requires examined rows to reconcile to inserts, updates, rejects, and duplicates.

BEGIN;

CREATE TABLE IF NOT EXISTS audit.etl_batch_log (
    batch_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    feed_name text NOT NULL
        CHECK (feed_name IN ('applicants', 'scholarships')),
    load_type text NOT NULL
        CHECK (load_type IN ('FULL', 'CDC')),
    logged_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    watermark_before timestamp,
    watermark_after timestamp,
    rows_examined bigint NOT NULL CHECK (rows_examined >= 0),
    inserted_rows bigint NOT NULL CHECK (inserted_rows >= 0),
    updated_rows bigint NOT NULL CHECK (updated_rows >= 0),
    rejected_rows bigint NOT NULL CHECK (rejected_rows >= 0),
    duplicates_removed bigint NOT NULL CHECK (duplicates_removed >= 0),
    CHECK (
        rows_examined =
            inserted_rows + updated_rows + rejected_rows + duplicates_removed
    )
);

COMMIT;