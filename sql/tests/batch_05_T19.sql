
BEGIN;

DO $$
DECLARE
    v_store_id INTEGER;
BEGIN
    INSERT INTO public.stores (
        store_name, opened_on, city
    )
    VALUES (
        'T19 Test Store', DATE '2026-01-01', 'Test City'
    )
    RETURNING store_id INTO v_store_id;

    -- NULL must be accepted.
    INSERT INTO public.store_status_history (
        store_id, event_type, scope, affected_share,
        treatment, source, reported_by, verification_status,
        start_date
    )
    VALUES (
        v_store_id, 'FLOOD', 'PARTIAL', NULL,
        'FLAG_ONLY', 'T19 test', 'tester', 'reported',
        DATE '2026-02-01'
    );

    RAISE NOTICE 'T-19 PASS: NULL accepted';

    -- Valid values must be accepted.
    INSERT INTO public.store_status_history (
        store_id, event_type, scope, affected_share,
        treatment, source, reported_by, verification_status,
        start_date
    )
    VALUES
        (v_store_id, 'FLOOD', 'PARTIAL', 0.25,
         'FLAG_ONLY', 'T19 test', 'tester', 'reported',
         DATE '2026-03-01'),
        (v_store_id, 'FLOOD', 'PARTIAL', 1.0,
         'FLAG_ONLY', 'T19 test', 'tester', 'reported',
         DATE '2026-04-01');

    RAISE NOTICE 'T-19 PASS: 0.25 and 1.0 accepted';

    -- Zero must be rejected.
    BEGIN
        INSERT INTO public.store_status_history (
            store_id, event_type, scope, affected_share,
            treatment, source, reported_by, verification_status,
            start_date
        )
        VALUES (
            v_store_id, 'FLOOD', 'PARTIAL', 0,
            'FLAG_ONLY', 'T19 test', 'tester', 'reported',
            DATE '2026-05-01'
        );

        RAISE EXCEPTION 'T-19 FAIL: zero accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T-19 PASS: zero rejected';
    END;

    -- Negative value must be rejected.
    BEGIN
        INSERT INTO public.store_status_history (
            store_id, event_type, scope, affected_share,
            treatment, source, reported_by, verification_status,
            start_date
        )
        VALUES (
            v_store_id, 'FLOOD', 'PARTIAL', -0.1,
            'FLAG_ONLY', 'T19 test', 'tester', 'reported',
            DATE '2026-06-01'
        );

        RAISE EXCEPTION 'T-19 FAIL: negative value accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T-19 PASS: negative value rejected';
    END;

    -- Value above 1 must be rejected.
    BEGIN
        INSERT INTO public.store_status_history (
            store_id, event_type, scope, affected_share,
            treatment, source, reported_by, verification_status,
            start_date
        )
        VALUES (
            v_store_id, 'FLOOD', 'PARTIAL', 1.5,
            'FLAG_ONLY', 'T19 test', 'tester', 'reported',
            DATE '2026-07-01'
        );

        RAISE EXCEPTION 'T-19 FAIL: value above 1 accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T-19 PASS: value above 1 rejected';
    END;
END $$;

ROLLBACK;
