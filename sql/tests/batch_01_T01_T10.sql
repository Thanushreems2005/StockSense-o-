
-- StockSense O
-- Batch 1: T-01 to T-10
-- Stores, clusters and memberships
-- All test data is rolled back at the end.

BEGIN;

-- TEST DATA SETUP

INSERT INTO public.stores
    (store_code, store_name, opened_on, city)
VALUES
    ('TEST_B1_A', 'Test Store A', '2024-01-01', 'Mysuru'),
    ('TEST_B1_B', 'Test Store B', '2024-01-01', 'Bengaluru');

INSERT INTO public.store_clusters
    (clustering_version, cluster_id, cluster_name,
     definition_ref, definition_hash)
VALUES
    ('test_v1', 1, 'Test Cluster 1', 'test/config.json', repeat('a', 64)),
    ('test_v2', 1, 'Test Cluster 1', 'test/config.json', repeat('b', 64)),
    ('test_v1', 2, 'Test Cluster 2', 'test/config.json', repeat('c', 64));


-- T-01: Duplicate store primary key must be rejected

DO $$
DECLARE
    test_id INTEGER;
BEGIN
    SELECT store_id INTO test_id
    FROM public.stores
    WHERE store_code = 'TEST_B1_A';

    BEGIN
        INSERT INTO public.stores
            (store_id, store_code, store_name, opened_on, city)
        OVERRIDING SYSTEM VALUE
        VALUES
            (test_id, 'TEST_DUP', 'Duplicate Store',
             '2024-01-01', 'Mysuru');

        RAISE EXCEPTION 'T-01 FAILED';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-01 PASS';
    END;
END $$;


-- T-02: Duplicate store_code rejected; NULL allowed

INSERT INTO public.stores
    (store_code, store_name, opened_on, city)
VALUES
    (NULL, 'Null Code A', '2024-01-01', 'Mysuru'),
    (NULL, 'Null Code B', '2024-01-01', 'Mysuru');

DO $$
BEGIN
    BEGIN
        INSERT INTO public.stores
            (store_code, store_name, opened_on, city)
        VALUES
            ('TEST_B1_A', 'Duplicate Code', '2024-01-01', 'Mysuru');

        RAISE EXCEPTION 'T-02 FAILED';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-02 PASS';
    END;
END $$;


-- T-03: Empty and whitespace-only store names rejected

DO $$
DECLARE
    invalid_name TEXT;
BEGIN
    FOREACH invalid_name IN ARRAY ARRAY['', ' ']
    LOOP
        BEGIN
            INSERT INTO public.stores
                (store_name, opened_on, city)
            VALUES
                (invalid_name, '2024-01-01', 'Mysuru');

            RAISE EXCEPTION 'T-03 FAILED';
        EXCEPTION
            WHEN check_violation THEN
                RAISE NOTICE 'T-03 PASS: invalid name rejected';
        END;
    END LOOP;
END $$;


-- T-04: Empty and NULL city rejected

DO $$
DECLARE
    invalid_city TEXT;
BEGIN
    FOREACH invalid_city IN ARRAY ARRAY[''::TEXT, NULL::TEXT]
    LOOP
        BEGIN
            INSERT INTO public.stores
                (store_name, opened_on, city)
            VALUES
                ('Test City', '2024-01-01', invalid_city);

            RAISE EXCEPTION 'T-04 FAILED';
        EXCEPTION
            WHEN check_violation OR not_null_violation THEN
                RAISE NOTICE 'T-04 PASS: invalid city rejected';
        END;
    END LOOP;
END $$;


-- T-05: closed_on cannot be earlier than opened_on

INSERT INTO public.stores
    (store_code, store_name, opened_on, closed_on, city)
VALUES
    ('TEST_B1_C', 'Same Day Store',
     '2024-01-01', '2024-01-01', 'Mysuru'),
    ('TEST_B1_D', 'Open Store',
     '2024-01-01', NULL, 'Mysuru');

DO $$
BEGIN
    BEGIN
        INSERT INTO public.stores
            (store_name, opened_on, closed_on, city)
        VALUES
            ('Invalid Date Store',
             '2024-01-10', '2024-01-09', 'Mysuru');

        RAISE EXCEPTION 'T-05 FAILED';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-05 PASS';
    END;
END $$;


-- T-06: Composite primary key in store_clusters

DO $$
BEGIN
    BEGIN
        INSERT INTO public.store_clusters
            (clustering_version, cluster_id,
             definition_ref, definition_hash)
        VALUES
            ('test_v1', 1, 'duplicate/config.json', repeat('d', 64));

        RAISE EXCEPTION 'T-06 FAILED';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-06 PASS';
    END;
END $$;


-- T-07: Membership primary key
-- Same store can belong to different clustering versions.

INSERT INTO public.store_cluster_memberships
    (store_id, clustering_version, cluster_id, start_date, end_date)
SELECT store_id, 'test_v1', 1, '2024-01-01', '2024-06-01'
FROM public.stores
WHERE store_code = 'TEST_B1_A';

INSERT INTO public.store_cluster_memberships
    (store_id, clustering_version, cluster_id, start_date, end_date)
SELECT store_id, 'test_v2', 1, '2024-01-01', '2024-06-01'
FROM public.stores
WHERE store_code = 'TEST_B1_A';

DO $$
DECLARE
    test_membership_id BIGINT;
    test_store_id INTEGER;
BEGIN
    SELECT membership_id, store_id
    INTO test_membership_id, test_store_id
    FROM public.store_cluster_memberships
    WHERE store_id = (
        SELECT store_id FROM public.stores
        WHERE store_code = 'TEST_B1_A'
    )
    AND clustering_version = 'test_v1';

    BEGIN
        INSERT INTO public.store_cluster_memberships
            (membership_id, store_id, clustering_version,
             cluster_id, start_date)
        OVERRIDING SYSTEM VALUE
        VALUES
            (test_membership_id, test_store_id,
             'test_v1', 2, '2024-07-01');

        RAISE EXCEPTION 'T-07 FAILED';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-07 PASS';
    END;
END $$;


-- T-08: Membership must reference an existing store

DO $$
BEGIN
    BEGIN
        INSERT INTO public.store_cluster_memberships
            (store_id, clustering_version, cluster_id, start_date)
        VALUES
            (-999999, 'test_v1', 1, '2024-07-01');

        RAISE EXCEPTION 'T-08 FAILED';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'T-08 PASS';
    END;
END $$;


-- T-09: Membership must reference a valid version + cluster pair

DO $$
BEGIN
    BEGIN
        INSERT INTO public.store_cluster_memberships
            (store_id, clustering_version, cluster_id, start_date)
        SELECT store_id, 'test_v2', 2, '2024-07-01'
        FROM public.stores
        WHERE store_code = 'TEST_B1_B';

        RAISE EXCEPTION 'T-09 FAILED';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'T-09 PASS';
    END;
END $$;


-- T-10: Membership end_date must be later than start_date

INSERT INTO public.store_cluster_memberships
    (store_id, clustering_version, cluster_id, start_date, end_date)
SELECT store_id, 'test_v1', 2, '2024-07-01', NULL
FROM public.stores
WHERE store_code = 'TEST_B1_B';

DO $$
DECLARE
    invalid_end DATE;
BEGIN
    FOREACH invalid_end IN ARRAY ARRAY[
        DATE '2024-07-01',
        DATE '2024-06-30'
    ]
    LOOP
        BEGIN
            INSERT INTO public.store_cluster_memberships
                (store_id, clustering_version, cluster_id,
                 start_date, end_date)
            SELECT store_id, 'test_v1', 2,
                   '2024-07-01', invalid_end
            FROM public.stores
            WHERE store_code = 'TEST_B1_B';

            RAISE EXCEPTION 'T-10 FAILED';
        EXCEPTION
            WHEN check_violation THEN
                RAISE NOTICE 'T-10 PASS: invalid date range rejected';
        END;
    END LOOP;
END $$;


-- CLEANUP: remove all temporary test records

ROLLBACK;
