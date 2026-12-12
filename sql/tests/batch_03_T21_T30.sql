
-- StockSense O
-- Batch 03: T-21 to T-30
-- Tables: seasons, categories, recipes
-- All test records are rolled back at the end.

BEGIN;

-- =========================================================
-- T-21: SEASONS - PRIMARY KEY, UNIQUE NAME, NON-EMPTY NAME
-- =========================================================

DO $$
DECLARE
    v_season_id INTEGER;
BEGIN
    INSERT INTO public.seasons
        (season_name, start_date, end_date)
    VALUES
        ('TEST_T21_A', '2090-01-01', '2090-06-01')
    RETURNING season_id INTO v_season_id;

    INSERT INTO public.seasons
        (season_name, start_date, end_date)
    VALUES
        ('TEST_T21_B', '2090-06-01', '2090-12-01');

    RAISE NOTICE 'T-21 PASS: distinct season names accepted';

    BEGIN
        INSERT INTO public.seasons
            (season_name, start_date, end_date)
        VALUES
            ('TEST_T21_A', '2091-01-01', '2091-06-01');

        RAISE EXCEPTION 'T-21 FAIL: duplicate season name accepted';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-21 PASS: duplicate season name rejected';
    END;

    BEGIN
        INSERT INTO public.seasons
            (season_name, start_date, end_date)
        VALUES
            ('   ', '2091-06-01', '2091-12-01');

        RAISE EXCEPTION 'T-21 FAIL: blank season name accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-21 PASS: blank season name rejected';
    END;

    BEGIN
        INSERT INTO public.seasons
            (season_id, season_name, start_date, end_date)
        OVERRIDING SYSTEM VALUE
        VALUES
            (v_season_id, 'TEST_T21_DUPLICATE_ID',
             '2092-01-01', '2092-06-01');

        RAISE EXCEPTION 'T-21 FAIL: duplicate season ID accepted';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-21 PASS: duplicate season ID rejected';
    END;
END $$;


-- =========================================================
-- T-22: SEASONS - DATE ORDERING
-- =========================================================

DO $$
BEGIN
    INSERT INTO public.seasons
        (season_name, start_date, end_date)
    VALUES
        ('TEST_T22_VALID', '2092-01-01', '2092-06-01');

    RAISE NOTICE 'T-22 PASS: valid season date range accepted';

    BEGIN
        INSERT INTO public.seasons
            (season_name, start_date, end_date)
        VALUES
            ('TEST_T22_EQUAL', '2092-06-01', '2092-06-01');

        RAISE EXCEPTION 'T-22 FAIL: equal dates accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-22 PASS: equal dates rejected';
    END;

    BEGIN
        INSERT INTO public.seasons
            (season_name, start_date, end_date)
        VALUES
            ('TEST_T22_REVERSED', '2092-12-01', '2092-07-01');

        RAISE EXCEPTION 'T-22 FAIL: reversed dates accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-22 PASS: reversed dates rejected';
    END;

    BEGIN
        INSERT INTO public.seasons
            (season_name, start_date, end_date)
        VALUES
            ('TEST_T22_NULL_END', '2093-01-01', NULL);

        RAISE EXCEPTION 'T-22 FAIL: NULL end_date accepted';
    EXCEPTION
        WHEN not_null_violation THEN
            RAISE NOTICE 'T-22 PASS: NULL end_date rejected';
    END;
END $$;


-- =========================================================
-- T-23: SEASONS - COMPARABLE SEASON FOREIGN KEY
--        AND NO SELF-REFERENCE
-- =========================================================

DO $$
DECLARE
    v_season_a INTEGER;
    v_season_b INTEGER;
BEGIN
    INSERT INTO public.seasons
        (season_name, start_date, end_date)
    VALUES
        ('TEST_T23_A', '2093-01-01', '2093-06-01')
    RETURNING season_id INTO v_season_a;

    INSERT INTO public.seasons
        (season_name, start_date, end_date, comparable_season_id)
    VALUES
        ('TEST_T23_B', '2093-06-01', '2093-12-01', v_season_a)
    RETURNING season_id INTO v_season_b;

    RAISE NOTICE 'T-23 PASS: valid comparable season accepted';

    BEGIN
        INSERT INTO public.seasons
            (season_name, start_date, end_date, comparable_season_id)
        VALUES
            ('TEST_T23_SELF', '2094-01-01', '2094-06-01',
             v_season_b + 1000000);

        RAISE EXCEPTION 'T-23 FAIL: missing comparable season accepted';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'T-23 PASS: missing comparable season rejected';
    END;

    BEGIN
        INSERT INTO public.seasons
            (season_name, start_date, end_date, comparable_season_id)
        VALUES
            ('TEST_T23_SELF_REF', '2094-06-01', '2094-12-01',
             v_season_b + 1);

        -- Replace this attempted reference with the actual self-reference
        -- in the next statement's dedicated test below.
        RAISE EXCEPTION 'T-23 FAIL: unexpected test path';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'T-23 CHECK: nonexistent reference rejected';
    END;

    BEGIN
        INSERT INTO public.seasons
            (season_id, season_name, start_date, end_date,
             comparable_season_id)
        OVERRIDING SYSTEM VALUE
        VALUES
            (v_season_b + 1000001, 'TEST_T23_SELF_PARENT',
             '2095-01-01', '2095-06-01',
             v_season_b + 1000001);

        RAISE EXCEPTION 'T-23 FAIL: self-comparison accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-23 PASS: self-comparison rejected';
    END;
END $$;


-- =========================================================
-- T-24: SEASONS - HALF-OPEN DATE RANGES
--        ADJACENT RANGES ALLOWED; OVERLAP REJECTED
-- =========================================================

DO $$
BEGIN
    INSERT INTO public.seasons
        (season_name, start_date, end_date)
    VALUES
        ('TEST_T24_A', '2096-01-01', '2096-06-01');

    INSERT INTO public.seasons
        (season_name, start_date, end_date)
    VALUES
        ('TEST_T24_B', '2096-06-01', '2096-12-01');

    RAISE NOTICE 'T-24 PASS: adjacent season ranges accepted';

    BEGIN
        INSERT INTO public.seasons
            (season_name, start_date, end_date)
        VALUES
            ('TEST_T24_OVERLAP', '2096-05-01', '2096-08-01');

        RAISE EXCEPTION 'T-24 FAIL: overlapping season accepted';
    EXCEPTION
        WHEN exclusion_violation THEN
            RAISE NOTICE 'T-24 PASS: overlapping season rejected';
    END;
END $$;


-- =========================================================
-- T-25: CATEGORIES - PRIMARY KEY
-- =========================================================

DO $$
DECLARE
    v_category_id INTEGER;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T25_A', NULL, 'test_t25_v1')
    RETURNING category_id INTO v_category_id;

    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T25_B', NULL, 'test_t25_v1');

    RAISE NOTICE 'T-25 PASS: distinct category IDs accepted';

    BEGIN
        INSERT INTO public.categories
            (category_id, category_name, parent_category_id,
             taxonomy_version)
        OVERRIDING SYSTEM VALUE
        VALUES
            (v_category_id, 'TEST_T25_DUPLICATE', NULL,
             'test_t25_v1');

        RAISE EXCEPTION 'T-25 FAIL: duplicate category ID accepted';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-25 PASS: duplicate category ID rejected';
    END;
END $$;


-- =========================================================
-- T-26: CATEGORIES - PARENT MUST BELONG TO SAME VERSION
-- =========================================================

DO $$
DECLARE
    v_parent_id INTEGER;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T26_PARENT', NULL, 'test_t26_v1')
    RETURNING category_id INTO v_parent_id;

    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T26_CHILD', v_parent_id, 'test_t26_v1');

    RAISE NOTICE 'T-26 PASS: parent in same taxonomy version accepted';

    BEGIN
        INSERT INTO public.categories
            (category_name, parent_category_id, taxonomy_version)
        VALUES
            ('TEST_T26_WRONG_VERSION', v_parent_id, 'test_t26_v2');

        RAISE EXCEPTION 'T-26 FAIL: cross-version parent accepted';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'T-26 PASS: cross-version parent rejected';
    END;
END $$;


-- =========================================================
-- T-27: CATEGORIES - NO SELF-PARENTING
-- =========================================================

DO $$
DECLARE
    v_category_id INTEGER;
BEGIN
    v_category_id :=
        nextval(pg_get_serial_sequence(
            'public.categories', 'category_id'
        ));

    BEGIN
        INSERT INTO public.categories
            (category_id, category_name, parent_category_id,
             taxonomy_version)
        OVERRIDING SYSTEM VALUE
        VALUES
            (v_category_id, 'TEST_T27_SELF',
             v_category_id, 'test_t27_v1');

        RAISE EXCEPTION 'T-27 FAIL: self-parenting accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-27 PASS: self-parenting rejected';
    END;
END $$;


-- =========================================================
-- T-28: CATEGORIES - UNIQUE NAME WITHIN PARENT/VERSION
-- =========================================================

DO $$
DECLARE
    v_parent_a INTEGER;
    v_parent_b INTEGER;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T28_PARENT_A', NULL, 'test_t28_v1')
    RETURNING category_id INTO v_parent_a;

    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T28_PARENT_B', NULL, 'test_t28_v1')
    RETURNING category_id INTO v_parent_b;

    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T28_SHARED', v_parent_a, 'test_t28_v1');

    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T28_SHARED', v_parent_b, 'test_t28_v1');

    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T28_SHARED', NULL, 'test_t28_v2');

    RAISE NOTICE 'T-28 PASS: same name under different parents and versions accepted';

    BEGIN
        INSERT INTO public.categories
            (category_name, parent_category_id, taxonomy_version)
        VALUES
            ('TEST_T28_TOP_DUPLICATE', NULL, 'test_t28_v1');

        INSERT INTO public.categories
            (category_name, parent_category_id, taxonomy_version)
        VALUES
            ('TEST_T28_TOP_DUPLICATE', NULL, 'test_t28_v1');

        RAISE EXCEPTION 'T-28 FAIL: duplicate top-level name accepted';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-28 PASS: duplicate top-level name rejected';
    END;
END $$;


-- =========================================================
-- T-29: CATEGORIES - NON-EMPTY NAME
-- =========================================================

DO $$
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T29_VALID', NULL, 'test_t29_v1');

    RAISE NOTICE 'T-29 PASS: valid category name accepted';

    BEGIN
        INSERT INTO public.categories
            (category_name, parent_category_id, taxonomy_version)
        VALUES
            ('   ', NULL, 'test_t29_v1');

        RAISE EXCEPTION 'T-29 FAIL: blank category name accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-29 PASS: blank category name rejected';
    END;
END $$;


-- =========================================================
-- T-30: RECIPES - COMPOSITE FOREIGN KEY
--        TAXONOMY VERSION AND CATEGORY MUST MATCH
-- =========================================================

DO $$
DECLARE
    v_category_id INTEGER;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T30_CATEGORY', NULL, 'test_t30_v1')
    RETURNING category_id INTO v_category_id;

    INSERT INTO public.recipes
        (category_id, taxonomy_version, attributes,
         attribute_hash, hash_version)
    VALUES
        (v_category_id, 'test_t30_v1',
         '{"fit":"regular"}'::jsonb,
         repeat('a', 64), 1);

    RAISE NOTICE 'T-30 PASS: recipe with matching category version accepted';

    BEGIN
        INSERT INTO public.recipes
            (category_id, taxonomy_version, attributes,
             attribute_hash, hash_version)
        VALUES
            (v_category_id, 'test_t30_v2',
             '{"fit":"slim"}'::jsonb,
             repeat('b', 64), 1);

        RAISE EXCEPTION 'T-30 FAIL: mismatched taxonomy version accepted';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'T-30 PASS: mismatched taxonomy version rejected';
    END;
END $$;


-- =========================================================
-- CLEANUP
-- =========================================================

ROLLBACK;

-- End of Batch 03
