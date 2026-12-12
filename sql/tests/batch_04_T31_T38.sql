
-- StockSense O
-- Batch 04: T-31 to T-38
-- Tables: recipes, skus
-- All test records are rolled back at the end.

BEGIN;


-- T31: Recipe hash uniqueness by taxonomy version

DO $$
DECLARE
    v_category_v1 INTEGER;
    v_category_v2 INTEGER;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T31_CATEGORY_V1', NULL, 'test_t31_v1')
    RETURNING category_id INTO v_category_v1;

    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T31_CATEGORY_V2', NULL, 'test_t31_v2')
    RETURNING category_id INTO v_category_v2;

    INSERT INTO public.recipes
        (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
    VALUES
        (v_category_v1, 'test_t31_v1',
         '{"fit":"regular"}', repeat('c', 64), 1);

    RAISE NOTICE 'T-31 CHECK: first recipe hash accepted';

    INSERT INTO public.recipes
        (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
    VALUES
        (v_category_v2, 'test_t31_v2',
         '{"fit":"regular"}', repeat('c', 64), 1);

    RAISE NOTICE 'T-31 PASS: same hash across different taxonomy versions accepted';

    BEGIN
        INSERT INTO public.recipes
            (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
        VALUES
            (v_category_v1, 'test_t31_v1',
             '{"fit":"slim"}', repeat('c', 64), 1);

        RAISE EXCEPTION 'T-31 FAIL: duplicate hash in same version accepted';

    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-31 PASS: duplicate hash in same taxonomy version rejected';
    END;
END $$;


-- T32: Deferred design decision.
-- No restriction on colour, color or size keys at this stage.

DO $$
BEGIN
    RAISE NOTICE 'T-32 DEFERRED: no restriction on colour, color or size keys';
END $$;


-- T33: SHA-256 hash format validation.
-- Exactly 64 lowercase hexadecimal characters are required.

DO $$
DECLARE
    v_category_id INTEGER;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T33_CATEGORY', NULL, 'test_t33_v1')
    RETURNING category_id INTO v_category_id;

    -- Valid lowercase hexadecimal hash.
    INSERT INTO public.recipes
        (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
    VALUES
        (v_category_id, 'test_t33_v1',
         '{"fit":"regular"}', repeat('a', 64), 1);

    RAISE NOTICE 'T-33 PASS: valid 64-character lowercase hexadecimal hash accepted';

    -- Uppercase hash must be rejected.
    BEGIN
        INSERT INTO public.recipes
            (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
        VALUES
            (v_category_id, 'test_t33_v1',
             '{"fit":"slim"}', repeat('A', 64), 1);

        RAISE EXCEPTION 'T-33 FAIL: uppercase hash accepted';

    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-33 PASS: uppercase hash rejected';
    END;

    -- 63-character hash must be rejected.
    BEGIN
        INSERT INTO public.recipes
            (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
        VALUES
            (v_category_id, 'test_t33_v1',
             '{"fit":"relaxed"}', repeat('a', 63), 1);

        RAISE EXCEPTION 'T-33 FAIL: 63-character hash accepted';

    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-33 PASS: 63-character hash rejected';
    END;

    -- Non-hexadecimal hash must be rejected.
    BEGIN
        INSERT INTO public.recipes
            (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
        VALUES
            (v_category_id, 'test_t33_v1',
             '{"fit":"oversized"}', repeat('g', 64), 1);

        RAISE EXCEPTION 'T-33 FAIL: non-hexadecimal hash accepted';

    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-33 PASS: non-hexadecimal hash rejected';
    END;
END $$;


-- T34: SKU primary key and recipe foreign key

DO $$
DECLARE
    v_category_id INTEGER;
    v_recipe_id INTEGER;
    v_sku_id BIGINT;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T34_CATEGORY', NULL, 'test_t34_v1')
    RETURNING category_id INTO v_category_id;

    INSERT INTO public.recipes
        (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
    VALUES
        (v_category_id, 'test_t34_v1',
         '{"fit":"regular"}', repeat('d', 64), 1)
    RETURNING recipe_id INTO v_recipe_id;

    INSERT INTO public.skus
        (recipe_id, sku_code, colour, size)
    VALUES
        (v_recipe_id, 'TEST_T34_SKU', 'navy', 'M')
    RETURNING sku_id INTO v_sku_id;

    RAISE NOTICE 'T-34 PASS: valid SKU accepted';

    -- Duplicate SKU primary key.
    BEGIN
        INSERT INTO public.skus
            (sku_id, recipe_id, sku_code, colour, size)
        OVERRIDING SYSTEM VALUE
        VALUES
            (v_sku_id, v_recipe_id, 'TEST_T34_DUPLICATE_ID', 'black', 'L');

        RAISE EXCEPTION 'T-34 FAIL: duplicate SKU ID accepted';

    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-34 PASS: duplicate SKU ID rejected';
    END;

    -- Nonexistent recipe reference.
    BEGIN
        INSERT INTO public.skus
            (recipe_id, sku_code, colour, size)
        VALUES
            (v_recipe_id + 1000000, 'TEST_T34_BAD_FK', 'black', 'L');

        RAISE EXCEPTION 'T-34 FAIL: nonexistent recipe accepted';

    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'T-34 PASS: nonexistent recipe rejected';
    END;
END $$;


-- T35: SKU uniqueness by recipe, colour and size

DO $$
DECLARE
    v_category_id INTEGER;
    v_recipe_id INTEGER;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T35_CATEGORY', NULL, 'test_t35_v1')
    RETURNING category_id INTO v_category_id;

    INSERT INTO public.recipes
        (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
    VALUES
        (v_category_id, 'test_t35_v1',
         '{"fit":"regular"}', repeat('e', 64), 1)
    RETURNING recipe_id INTO v_recipe_id;

    INSERT INTO public.skus
        (recipe_id, sku_code, colour, size)
    VALUES
        (v_recipe_id, 'TEST_T35_SKU_A', 'navy', 'M');

    RAISE NOTICE 'T-35 CHECK: first recipe-colour-size combination accepted';

    BEGIN
        INSERT INTO public.skus
            (recipe_id, sku_code, colour, size)
        VALUES
            (v_recipe_id, 'TEST_T35_SKU_B', 'navy', 'M');

        RAISE EXCEPTION 'T-35 FAIL: duplicate recipe-colour-size accepted';

    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-35 PASS: duplicate recipe-colour-size rejected';
    END;
END $$;


-- T36: Nullable unique SKU code

DO $$
DECLARE
    v_category_id INTEGER;
    v_recipe_id INTEGER;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T36_CATEGORY', NULL, 'test_t36_v1')
    RETURNING category_id INTO v_category_id;

    INSERT INTO public.recipes
        (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
    VALUES
        (v_category_id, 'test_t36_v1',
         '{"fit":"regular"}', repeat('f', 64), 1)
    RETURNING recipe_id INTO v_recipe_id;

    INSERT INTO public.skus
        (recipe_id, sku_code, colour, size)
    VALUES
        (v_recipe_id, NULL, 'black', 'S');

    INSERT INTO public.skus
        (recipe_id, sku_code, colour, size)
    VALUES
        (v_recipe_id, NULL, 'black', 'M');

    RAISE NOTICE 'T-36 PASS: multiple NULL SKU codes accepted';

    INSERT INTO public.skus
        (recipe_id, sku_code, colour, size)
    VALUES
        (v_recipe_id, 'TEST_T36_UNIQUE_CODE', 'blue', 'S');

    BEGIN
        INSERT INTO public.skus
            (recipe_id, sku_code, colour, size)
        VALUES
            (v_recipe_id, 'TEST_T36_UNIQUE_CODE', 'blue', 'M');

        RAISE EXCEPTION 'T-36 FAIL: duplicate non-NULL SKU code accepted';

    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'T-36 PASS: duplicate non-NULL SKU code rejected';
    END;
END $$;


-- T37: Colour and size non-empty validation

DO $$
DECLARE
    v_category_id INTEGER;
    v_recipe_id INTEGER;
BEGIN
    INSERT INTO public.categories
        (category_name, parent_category_id, taxonomy_version)
    VALUES
        ('TEST_T37_CATEGORY', NULL, 'test_t37_v1')
    RETURNING category_id INTO v_category_id;

    -- Use a valid hexadecimal hash.
    INSERT INTO public.recipes
        (category_id, taxonomy_version, attributes, attribute_hash, hash_version)
    VALUES
        (v_category_id, 'test_t37_v1',
         '{"fit":"regular"}', repeat('b', 64), 1)
    RETURNING recipe_id INTO v_recipe_id;

    INSERT INTO public.skus
        (recipe_id, sku_code, colour, size)
    VALUES
        (v_recipe_id, 'TEST_T37_VALID', 'navy', 'M');

    RAISE NOTICE 'T-37 PASS: valid colour and size accepted';

    -- Blank colour must be rejected.
    BEGIN
        INSERT INTO public.skus
            (recipe_id, sku_code, colour, size)
        VALUES
            (v_recipe_id, 'TEST_T37_BLANK_COLOUR', '   ', 'L');

        RAISE EXCEPTION 'T-37 FAIL: blank colour accepted';

    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-37 PASS: blank colour rejected';
    END;

    -- Blank size must be rejected.
    BEGIN
        INSERT INTO public.skus
            (recipe_id, sku_code, colour, size)
        VALUES
            (v_recipe_id, 'TEST_T37_BLANK_SIZE', 'black', '   ');

        RAISE EXCEPTION 'T-37 FAIL: blank size accepted';

    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'T-37 PASS: blank size rejected';
    END;

    RAISE NOTICE 'T-37 NOTE: lowercase colour normalization remains a loader-level rule';
END $$;


-- T38: PostgreSQL environment requirements

DO $$
DECLARE
    v_extension_exists BOOLEAN;
    v_server_version INTEGER;
BEGIN
    SELECT EXISTS (
        SELECT 1
        FROM pg_extension
        WHERE extname = 'btree_gist'
    )
    INTO v_extension_exists;

    IF NOT v_extension_exists THEN
        RAISE EXCEPTION 'T-38 FAIL: btree_gist extension is missing';
    END IF;

    RAISE NOTICE 'T-38 PASS: btree_gist extension is installed';

    v_server_version := current_setting('server_version_num')::INTEGER;

    IF v_server_version < 150000 THEN
        RAISE EXCEPTION 'T-38 FAIL: PostgreSQL 15 or later is required';
    END IF;

    RAISE NOTICE 'T-38 PASS: PostgreSQL 15 or later detected (version number: %)',
        v_server_version;
END $$;


ROLLBACK;
