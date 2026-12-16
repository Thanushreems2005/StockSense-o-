CREATE TABLE public.categories (
    category_id INTEGER GENERATED ALWAYS AS IDENTITY,
    category_name TEXT NOT NULL,
    parent_category_id INTEGER,
    taxonomy_version TEXT NOT NULL,

    CONSTRAINT pk_categories
        PRIMARY KEY (category_id),

    CONSTRAINT uq_categories_version_id
        UNIQUE (taxonomy_version, category_id),

    CONSTRAINT fk_categories_parent
        FOREIGN KEY (taxonomy_version, parent_category_id)
        REFERENCES public.categories (taxonomy_version, category_id),

    CONSTRAINT chk_categories_name
        CHECK (LENGTH(TRIM(category_name)) > 0),

    CONSTRAINT chk_categories_not_self_parent
        CHECK (
            parent_category_id IS NULL
            OR parent_category_id <> category_id
        ),

    CONSTRAINT uq_categories_parent_name
        UNIQUE NULLS NOT DISTINCT (
            taxonomy_version,
            parent_category_id,
            category_name
        )
);