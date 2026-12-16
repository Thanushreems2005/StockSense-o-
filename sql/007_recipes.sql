CREATE TABLE public.recipes (
    recipe_id INTEGER GENERATED ALWAYS AS IDENTITY,
    category_id INTEGER NOT NULL,
    taxonomy_version TEXT NOT NULL,
    attributes JSONB NOT NULL,
    attribute_hash CHAR(64) NOT NULL,
    hash_version INTEGER NOT NULL,

    CONSTRAINT pk_recipes
        PRIMARY KEY (recipe_id),

    CONSTRAINT fk_recipes_category
        FOREIGN KEY (taxonomy_version, category_id)
        REFERENCES public.categories (taxonomy_version, category_id),

    CONSTRAINT uq_recipes_hash_version
        UNIQUE (attribute_hash, taxonomy_version),

    -- Hash must be exactly 64 lowercase hexadecimal characters.
    -- Same name and rule as the CHECK added by hand to the live database.
    CONSTRAINT chk_recipes_attribute_hash_format
        CHECK (attribute_hash ~ '^[0-9a-f]{64}$')
);