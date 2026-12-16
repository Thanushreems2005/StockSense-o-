
-- StockSense O
-- Batch 2: T-11 to T-20
-- Membership overlap and store status history
--
-- Run the COMPLETE script in pgAdmin.
-- All temporary test data is rolled back.

BEGIN;

-- =====================================================
-- TEST DATA SETUP
-- =====================================================

INSERT INTO public.stores
    (store_code, store_name, opened_on, city)
VALUES
    ('TEST_B2_A', 'Batch 2 Store A', '2024-01-01', 'Mysuru'),
    ('TEST_B2_B', 'Batch 2 Store B', '2024-01-01', 'Bengaluru');

INSERT INTO public.store_clusters
    (clustering_version, cluster_id, cluster_name,
     definition_ref, definition_hash)
VALUES
    ('test_b2_v1', 1, 'Batch 2 Cluster 1',
     'test/b2.json', repeat('a', 64)),
    ('test_b2_v2', 1, 'Batch 2 Cluster 1',
     'test/b2.json', repeat('b', 64));


-- =====================================================
-- T-11: Membership overlap exclusion constraint
--
-- Must accept:
-- Adjacent intervals for same store/version.
-- Overlapping intervals for different versions.
--
-- Must reject:
-- Overlapping intervals for same store/version.
-- A second open-ended interval for same store/version.
-- =====================================================

INSERT INTO public.store_cluster_memberships
    (store_id, clustering_version, cluster_id, start_date, end_date)
SELECT store_id, 'test_b2_v1', 1, '2024-01-01', '2024-02-01'
FROM public.stores WHERE store_code = 'TEST_B2_A';

INSERT INTO public.store_cluster_memberships
    (store_id, clustering_version, cluster_id, start_date, end_date)
SELECT store_id, 'test_b2_v1', 1, '2024-02-01', '2024-03-01'
FROM public.stores WHERE store_code = 'TEST_B2_A';

INSERT INTO public.store_cluster_memberships
    (store_id, clustering_version, cluster_id, start_date, end_date)
SELECT store_id, 'test_b2_v2', 1, '2024-01-15', '2024-02-15'
FROM public.stores WHERE store_code = 'TEST_B2_A';

DO $$ BEGIN RAISE NOTICE 'T-11 PASS: adjacent ranges and cross-version overlap accepted'; END $$;

DO $$
DECLARE
    test_store_id INTEGER;
    v_constraint TEXT;
BEGIN
    SELECT store_id INTO test_store_id
    FROM public.stores
    WHERE store_code = 'TEST_B2_A';

    BEGIN
        INSERT INTO public.store_cluster_memberships
            (store_id, clustering_version, cluster_id,
             start_date, end_date)
        VALUES
            (test_store_id, 'test_b2_v1', 1,
             '2024-01-15', '2024-02-15');

        RAISE EXCEPTION 'T-11 FAIL: overlapping membership was accepted';
    EXCEPTION
        WHEN exclusion_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'ex_memberships_no_overlap' THEN
                RAISE EXCEPTION 'T-11 FAIL: expected ex_memberships_no_overlap but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-11 PASS: overlapping membership rejected (ex_memberships_no_overlap)';
    END;

    BEGIN
        INSERT INTO public.store_cluster_memberships
            (store_id, clustering_version, cluster_id,
             start_date, end_date)
        VALUES
            (test_store_id, 'test_b2_v1', 1,
             '2024-03-01', NULL);

        INSERT INTO public.store_cluster_memberships
            (store_id, clustering_version, cluster_id,
             start_date, end_date)
        VALUES
            (test_store_id, 'test_b2_v1', 1,
             '2024-04-01', NULL);

        RAISE EXCEPTION 'T-11 FAIL: second open-ended membership accepted';
    EXCEPTION
        WHEN exclusion_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'ex_memberships_no_overlap' THEN
                RAISE EXCEPTION 'T-11 FAIL: expected ex_memberships_no_overlap but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-11 PASS: second open-ended membership rejected (ex_memberships_no_overlap)';
    END;
END $$;


-- =====================================================
-- T-12: Status history primary key
-- Must reject duplicate status history ID.
-- =====================================================

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date)
SELECT store_id, 'RENOVATION', 'FULL', 'FLAG_ONLY',
       'test', 'tester', 'reported', '2024-01-10'
FROM public.stores
WHERE store_code = 'TEST_B2_A';

DO $$
DECLARE
    test_status_id BIGINT;
    test_store_id INTEGER;
    v_constraint TEXT;
BEGIN
    SELECT store_status_history_id, store_id
    INTO test_status_id, test_store_id
    FROM public.store_status_history
    WHERE store_id = (
        SELECT store_id FROM public.stores
        WHERE store_code = 'TEST_B2_A'
    )
    AND event_type = 'RENOVATION';

    BEGIN
        INSERT INTO public.store_status_history
            (store_status_history_id, store_id, event_type, scope,
             treatment, source, reported_by, verification_status,
             start_date)
        OVERRIDING SYSTEM VALUE
        VALUES
            (test_status_id, test_store_id, 'FLOOD', 'FULL',
             'FLAG_ONLY', 'test', 'tester', 'reported',
             '2024-02-01');

        RAISE EXCEPTION 'T-12 FAIL: duplicate status ID accepted';
    EXCEPTION
        WHEN unique_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'pk_store_status_history' THEN
                RAISE EXCEPTION 'T-12 FAIL: expected pk_store_status_history but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-12 PASS: duplicate status ID rejected (pk_store_status_history)';
    END;
END $$;


-- =====================================================
-- T-13: Status history must reference an existing store
-- =====================================================

DO $$
DECLARE
    v_constraint TEXT;
BEGIN
    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date)
        VALUES
            (-999999, 'FLOOD', 'FULL', 'FLAG_ONLY',
             'test', 'tester', 'reported', '2024-01-01');

        RAISE EXCEPTION 'T-13 FAIL: missing store accepted';
    EXCEPTION
        WHEN foreign_key_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'fk_status_history_store' THEN
                RAISE EXCEPTION 'T-13 FAIL: expected fk_status_history_store but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-13 PASS: missing store rejected (fk_status_history_store)';
    END;
END $$;


-- =====================================================
-- T-14: Status history date validation
-- Valid: end_date after start_date.
-- Valid: NULL end_date with FLAG_ONLY.
-- Invalid: equal or earlier end_date.
-- =====================================================

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date, end_date)
SELECT store_id, 'FLOOD', 'PARTIAL', 'FLAG_ONLY',
       'test', 'tester', 'reported',
       '2024-03-01', '2024-04-01'
FROM public.stores
WHERE store_code = 'TEST_B2_A';

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date, end_date)
SELECT store_id, 'CLOSURE', 'FULL', 'FLAG_ONLY',
       'test', 'tester', 'reported',
       '2024-05-01', NULL
FROM public.stores
WHERE store_code = 'TEST_B2_B';

DO $$
DECLARE
    invalid_end DATE;
    v_constraint TEXT;
BEGIN
    FOREACH invalid_end IN ARRAY ARRAY[
        DATE '2024-06-01',
        DATE '2024-05-31'
    ]
    LOOP
        BEGIN
            INSERT INTO public.store_status_history
                (store_id, event_type, scope, treatment, source,
                 reported_by, verification_status, start_date, end_date)
            SELECT store_id, 'RENOVATION', 'FULL', 'FLAG_ONLY',
                   'test', 'tester', 'reported',
                   '2024-06-01', invalid_end
            FROM public.stores
            WHERE store_code = 'TEST_B2_B';

            RAISE EXCEPTION 'T-14 FAIL: invalid date range accepted';
        EXCEPTION
            WHEN check_violation THEN
                GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
                IF v_constraint IS DISTINCT FROM 'chk_status_history_dates' THEN
                    RAISE EXCEPTION 'T-14 FAIL: expected chk_status_history_dates but % fired', v_constraint;
                END IF;
                RAISE NOTICE 'T-14 PASS: invalid date range rejected (chk_status_history_dates)';
        END;
    END LOOP;
END $$;


-- =====================================================
-- T-15: UNIQUE (store_id, event_type, start_date)
--
-- Same store, different event types, same date: allowed.
-- Same store and event type, different dates: allowed.
-- Same store, event type and start date: rejected.
-- =====================================================

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date)
SELECT store_id, 'FLOOD', 'PARTIAL', 'FLAG_ONLY',
       'test', 'tester', 'reported', '2024-07-01'
FROM public.stores
WHERE store_code = 'TEST_B2_A';

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date)
SELECT store_id, 'RENOVATION', 'FULL', 'FLAG_ONLY',
       'test', 'tester', 'reported', '2024-07-01'
FROM public.stores
WHERE store_code = 'TEST_B2_A';

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date)
SELECT store_id, 'FLOOD', 'PARTIAL', 'FLAG_ONLY',
       'test', 'tester', 'reported', '2024-08-01'
FROM public.stores
WHERE store_code = 'TEST_B2_A';

DO $$ BEGIN RAISE NOTICE 'T-15 PASS: different event types / different dates accepted'; END $$;

DO $$
DECLARE
    v_constraint TEXT;
BEGIN
    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date)
        SELECT store_id, 'FLOOD', 'PARTIAL', 'FLAG_ONLY',
               'test', 'tester', 'reported', '2024-07-01'
        FROM public.stores
        WHERE store_code = 'TEST_B2_A';

        RAISE EXCEPTION 'T-15 FAIL: duplicate status event accepted';
    EXCEPTION
        WHEN unique_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'uq_status_history_event' THEN
                RAISE EXCEPTION 'T-15 FAIL: expected uq_status_history_event but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-15 PASS: duplicate status event rejected (uq_status_history_event)';
    END;
END $$;


-- =====================================================
-- T-16: Allowed values for event_type, scope, treatment,
-- and verification_status.
--
-- Each valid value should be accepted.
-- Each invalid value should be rejected.
-- =====================================================

DO $$
DECLARE
    test_store_id INTEGER;
    invalid_value TEXT;
    v_constraint TEXT;
BEGIN
    SELECT store_id INTO test_store_id
    FROM public.stores WHERE store_code = 'TEST_B2_B';

    -- Valid event types
    FOREACH invalid_value IN ARRAY ARRAY[
        'CLOSURE', 'RENOVATION', 'FLOOD', 'OTHER'
    ]
    LOOP
        BEGIN
            INSERT INTO public.store_status_history
                (store_id, event_type, scope, treatment, source,
                 reported_by, verification_status, start_date, notes)
            VALUES
                (test_store_id, invalid_value, 'FULL', 'FLAG_ONLY',
                 'test', 'tester', 'reported',
                 '2024-09-01', 'Test event');

            RAISE NOTICE 'T-16 CHECK: event_type % accepted', invalid_value;
        EXCEPTION
            WHEN check_violation THEN
                RAISE EXCEPTION 'T-16 FAIL: valid event_type % rejected', invalid_value;
        END;
    END LOOP;

    -- Invalid event type
    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date, notes)
        VALUES
            (test_store_id, 'FIRE', 'FULL', 'FLAG_ONLY',
             'test', 'tester', 'reported', '2024-09-02', 'Test');

        RAISE EXCEPTION 'T-16 FAIL: invalid event_type accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_event_type' THEN
                RAISE EXCEPTION 'T-16 FAIL: expected chk_status_event_type but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-16 PASS: invalid event_type rejected (chk_status_event_type)';
    END;

    -- Invalid scope
    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date)
        VALUES
            (test_store_id, 'FLOOD', 'HALF', 'FLAG_ONLY',
             'test', 'tester', 'reported', '2024-09-03');

        RAISE EXCEPTION 'T-16 FAIL: invalid scope accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_scope' THEN
                RAISE EXCEPTION 'T-16 FAIL: expected chk_status_scope but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-16 PASS: invalid scope rejected (chk_status_scope)';
    END;

    -- Invalid treatment
    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date, end_date)
        VALUES
            (test_store_id, 'FLOOD', 'FULL', 'DELETE',
             'test', 'tester', 'verified', '2024-09-04', '2024-09-20');

        RAISE EXCEPTION 'T-16 FAIL: invalid treatment accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_treatment' THEN
                RAISE EXCEPTION 'T-16 FAIL: expected chk_status_treatment but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-16 PASS: invalid treatment rejected (chk_status_treatment)';
    END;

    -- Invalid verification status
    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date)
        VALUES
            (test_store_id, 'FLOOD', 'FULL', 'FLAG_ONLY',
             'test', 'tester', 'maybe', '2024-09-05');

        RAISE EXCEPTION 'T-16 FAIL: invalid verification status accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_verification' THEN
                RAISE EXCEPTION 'T-16 FAIL: expected chk_status_verification but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-16 PASS: invalid verification status rejected (chk_status_verification)';
    END;
END $$;


-- =====================================================
-- T-17: Treatment must be compatible with verification
--
-- EXCLUDE + verified: allowed.
-- FLAG_ONLY + reported: allowed.
-- EXCLUDE + reported: rejected.
-- ADJUST + rejected: rejected.
-- =====================================================

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date, end_date)
SELECT store_id, 'FLOOD', 'FULL', 'EXCLUDE',
       'test', 'tester', 'verified',
       '2024-10-01', '2024-10-10'
FROM public.stores WHERE store_code = 'TEST_B2_B';

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date)
SELECT store_id, 'RENOVATION', 'PARTIAL', 'FLAG_ONLY',
       'test', 'tester', 'reported', '2024-10-11'
FROM public.stores WHERE store_code = 'TEST_B2_B';

-- The two INSERTs above are the allowed cases for both T-17 and T-18.
DO $$ BEGIN RAISE NOTICE 'T-17 PASS: verified EXCLUDE and reported FLAG_ONLY accepted'; END $$;
DO $$ BEGIN RAISE NOTICE 'T-18 PASS: EXCLUDE with end date and FLAG_ONLY with NULL end date accepted'; END $$;

DO $$
DECLARE
    test_store_id INTEGER;
    v_constraint TEXT;
BEGIN
    SELECT store_id INTO test_store_id
    FROM public.stores WHERE store_code = 'TEST_B2_B';

    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date, end_date)
        VALUES
            (test_store_id, 'FLOOD', 'FULL', 'EXCLUDE',
             'test', 'tester', 'reported',
             '2024-10-12', '2024-10-20');

        RAISE EXCEPTION 'T-17 FAIL: unverified EXCLUDE accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_history_treatment_verified' THEN
                RAISE EXCEPTION 'T-17 FAIL: expected chk_status_history_treatment_verified but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-17 PASS: unverified EXCLUDE rejected (chk_status_history_treatment_verified)';
    END;

    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date, end_date)
        VALUES
            (test_store_id, 'FLOOD', 'FULL', 'ADJUST',
             'test', 'tester', 'rejected',
             '2024-10-21', '2024-10-25');

        RAISE EXCEPTION 'T-17 FAIL: rejected ADJUST accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_history_treatment_verified' THEN
                RAISE EXCEPTION 'T-17 FAIL: expected chk_status_history_treatment_verified but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-17 PASS: rejected ADJUST rejected (chk_status_history_treatment_verified)';
    END;
END $$;


-- =====================================================
-- T-18: Open-ended events cannot use EXCLUDE or ADJUST
--
-- EXCLUDE + verified + end date: allowed.
-- FLAG_ONLY + NULL end date: allowed.
-- EXCLUDE + NULL end date: rejected.
-- ADJUST + NULL end date: rejected.
-- =====================================================

DO $$
DECLARE
    test_store_id INTEGER;
    v_constraint TEXT;
BEGIN
    SELECT store_id INTO test_store_id
    FROM public.stores WHERE store_code = 'TEST_B2_B';

    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date)
        VALUES
            (test_store_id, 'FLOOD', 'FULL', 'EXCLUDE',
             'test', 'tester', 'verified', '2024-11-01');

        RAISE EXCEPTION 'T-18 FAIL: open-ended EXCLUDE accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_history_open_event' THEN
                RAISE EXCEPTION 'T-18 FAIL: expected chk_status_history_open_event but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-18 PASS: open-ended EXCLUDE rejected (chk_status_history_open_event)';
    END;

    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date)
        VALUES
            (test_store_id, 'FLOOD', 'FULL', 'ADJUST',
             'test', 'tester', 'verified', '2024-11-02');

        RAISE EXCEPTION 'T-18 FAIL: open-ended ADJUST accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_history_open_event' THEN
                RAISE EXCEPTION 'T-18 FAIL: expected chk_status_history_open_event but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-18 PASS: open-ended ADJUST rejected (chk_status_history_open_event)';
    END;
END $$;


-- =====================================================
-- T-19: Test affected_share values
-- C-23 is proposed, so this only verifies that
-- a valid affected_share value can be stored.
-- =====================================================

DO $$
DECLARE
    test_store_id INTEGER;
BEGIN
    SELECT store_id
    INTO test_store_id
    FROM public.stores
    WHERE store_code = 'TEST_B2_B';

    IF test_store_id IS NULL THEN
        RAISE EXCEPTION 'T-19 FAILED: test store not found';
    END IF;

    INSERT INTO public.store_status_history
        (store_id, event_type, scope, affected_share,
         treatment, source, reported_by,
         verification_status, start_date)
    VALUES
        (test_store_id, 'FLOOD', 'PARTIAL', 0.5000,
         'FLAG_ONLY', 'test', 'tester',
         'reported', '2024-12-01');

    RAISE NOTICE 'T-19 PASS: valid affected_share accepted';
END $$;

-- =====================================================
-- T-20: OTHER events require a non-empty notes value.
--
-- OTHER with a note: allowed.
-- CLOSURE without a note: allowed.
-- OTHER with NULL or blank notes: rejected.
-- =====================================================

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date, notes)
SELECT store_id, 'OTHER', 'FULL', 'FLAG_ONLY',
       'test', 'tester', 'reported',
       '2025-01-01', 'Other event description'
FROM public.stores WHERE store_code = 'TEST_B2_B';

INSERT INTO public.store_status_history
    (store_id, event_type, scope, treatment, source,
     reported_by, verification_status, start_date)
SELECT store_id, 'CLOSURE', 'FULL', 'FLAG_ONLY',
       'test', 'tester', 'reported', '2025-01-02'
FROM public.stores WHERE store_code = 'TEST_B2_B';

DO $$ BEGIN RAISE NOTICE 'T-20 PASS: OTHER with notes and CLOSURE without notes accepted'; END $$;

DO $$
DECLARE
    test_store_id INTEGER;
    v_constraint TEXT;
BEGIN
    SELECT store_id INTO test_store_id
    FROM public.stores WHERE store_code = 'TEST_B2_B';

    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date, notes)
        VALUES
            (test_store_id, 'OTHER', 'FULL', 'FLAG_ONLY',
             'test', 'tester', 'reported', '2025-01-03', NULL);

        RAISE EXCEPTION 'T-20 FAIL: OTHER with NULL notes accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_other_notes' THEN
                RAISE EXCEPTION 'T-20 FAIL: expected chk_status_other_notes but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-20 PASS: OTHER with NULL notes rejected (chk_status_other_notes)';
    END;

    BEGIN
        INSERT INTO public.store_status_history
            (store_id, event_type, scope, treatment, source,
             reported_by, verification_status, start_date, notes)
        VALUES
            (test_store_id, 'OTHER', 'FULL', 'FLAG_ONLY',
             'test', 'tester', 'reported', '2025-01-04', '   ');

        RAISE EXCEPTION 'T-20 FAIL: OTHER with blank notes accepted';
    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            IF v_constraint IS DISTINCT FROM 'chk_status_other_notes' THEN
                RAISE EXCEPTION 'T-20 FAIL: expected chk_status_other_notes but % fired', v_constraint;
            END IF;
            RAISE NOTICE 'T-20 PASS: OTHER with blank notes rejected (chk_status_other_notes)';
    END;
END $$;


-- =====================================================
-- CLEANUP
-- =====================================================

ROLLBACK;
