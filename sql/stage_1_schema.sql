
-- StockSense O
-- Stage 1: Create stores table

CREATE TABLE public.stores (

    store_id INTEGER GENERATED ALWAYS AS IDENTITY,

    store_code TEXT UNIQUE,

    store_name TEXT NOT NULL,

    opened_on DATE NOT NULL,

    closed_on DATE,

    city TEXT NOT NULL,

    state TEXT,

    CONSTRAINT pk_stores
        PRIMARY KEY (store_id),

    CONSTRAINT chk_stores_name
        CHECK (LENGTH(TRIM(store_name)) > 0),

    CONSTRAINT chk_stores_city
        CHECK (LENGTH(TRIM(city)) > 0),

    CONSTRAINT chk_stores_dates
        CHECK (
            closed_on IS NULL
            OR closed_on >= opened_on
        )

);
