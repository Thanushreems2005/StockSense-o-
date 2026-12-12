
-- StockSense O
-- Stage 1: Create seasons table

CREATE TABLE public.seasons (

    season_id INTEGER GENERATED ALWAYS AS IDENTITY,

    season_name TEXT NOT NULL,

    start_date DATE NOT NULL,

    end_date DATE NOT NULL,

    comparable_season_id INTEGER,

    CONSTRAINT pk_seasons
        PRIMARY KEY (season_id),

    CONSTRAINT uq_seasons_name
        UNIQUE (season_name),

    CONSTRAINT fk_seasons_comparable
        FOREIGN KEY (comparable_season_id)
        REFERENCES public.seasons (season_id),

    CONSTRAINT chk_seasons_name
        CHECK (LENGTH(TRIM(season_name)) > 0),

    CONSTRAINT chk_seasons_dates
        CHECK (end_date > start_date),

    CONSTRAINT chk_seasons_not_self_comparable
        CHECK (
            comparable_season_id IS NULL
            OR comparable_season_id <> season_id
        ),

    CONSTRAINT ex_seasons_no_overlap
        EXCLUDE USING gist (
            daterange(start_date, end_date, '[)') WITH &&
        )

);
