CREATE TABLE public.skus (
    sku_id BIGINT GENERATED ALWAYS AS IDENTITY,
    recipe_id INTEGER NOT NULL,
    sku_code TEXT UNIQUE,
    colour TEXT NOT NULL,
    size TEXT NOT NULL,

    CONSTRAINT pk_skus
        PRIMARY KEY (sku_id),

    CONSTRAINT fk_skus_recipe
        FOREIGN KEY (recipe_id)
        REFERENCES public.recipes (recipe_id),

    CONSTRAINT chk_skus_colour
        CHECK (LENGTH(TRIM(colour)) > 0),

    CONSTRAINT chk_skus_size
        CHECK (LENGTH(TRIM(size)) > 0),

    CONSTRAINT uq_skus_recipe_colour_size
        UNIQUE (recipe_id, colour, size)
);