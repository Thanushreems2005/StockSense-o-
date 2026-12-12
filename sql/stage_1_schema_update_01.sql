
ALTER TABLE public.store_status_history
ADD CONSTRAINT chk_status_affected_share
CHECK (
    affected_share IS NULL
    OR (
        affected_share > 0
        AND affected_share <= 1
    )
);
