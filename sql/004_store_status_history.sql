
-- StockSense O
-- Stage 1: Create store_status_history table

CREATE TABLE public.store_status_history (

    store_status_history_id BIGINT GENERATED ALWAYS AS IDENTITY,

    store_id INTEGER NOT NULL,

    event_type TEXT NOT NULL,

    scope TEXT NOT NULL,

    affected_share NUMERIC(5,4),

    treatment TEXT NOT NULL,

    source TEXT NOT NULL,

    reported_by TEXT NOT NULL,

    reported_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    verification_status TEXT NOT NULL,

    evidence_ref TEXT,

    notes TEXT,

    start_date DATE NOT NULL,

    end_date DATE,

    CONSTRAINT pk_store_status_history
        PRIMARY KEY (store_status_history_id),

    CONSTRAINT fk_status_history_store
        FOREIGN KEY (store_id)
        REFERENCES public.stores (store_id),

    CONSTRAINT uq_status_history_event
        UNIQUE (store_id, event_type, start_date),

    CONSTRAINT chk_status_history_dates
        CHECK (
            end_date IS NULL
            OR end_date > start_date
        ),

    CONSTRAINT chk_status_event_type
        CHECK (
            event_type IN (
                'CLOSURE',
                'RENOVATION',
                'FLOOD',
                'OTHER'
            )
        ),

    CONSTRAINT chk_status_scope
        CHECK (
            scope IN ('FULL', 'PARTIAL')
        ),

    -- Folded in from stage_1_schema_update_01.sql:
    -- affected_share is empty, or greater than 0 and at most 1.
    CONSTRAINT chk_status_affected_share
        CHECK (
            affected_share IS NULL
            OR (
                affected_share > 0
                AND affected_share <= 1
            )
        ),

    CONSTRAINT chk_status_treatment
        CHECK (
            treatment IN (
                'KEEP',
                'FLAG_ONLY',
                'EXCLUDE',
                'ADJUST'
            )
        ),

    CONSTRAINT chk_status_verification
        CHECK (
            verification_status IN (
                'reported',
                'verified',
                'rejected'
            )
        ),

    CONSTRAINT chk_status_other_notes
        CHECK (
            event_type <> 'OTHER'
            OR BTRIM(COALESCE(notes, '')) <> ''
        ),

    CONSTRAINT chk_status_history_treatment_verified
        CHECK (
            treatment IN ('KEEP', 'FLAG_ONLY')
            OR verification_status = 'verified'
        ),

    CONSTRAINT chk_status_history_open_event
        CHECK (
            end_date IS NOT NULL
            OR treatment IN ('KEEP', 'FLAG_ONLY')
        )

);
