
-- StockSense O
-- Stage 1: Create store_cluster_memberships table

-- btree_gist is installed once by sql/bootstrap.sql

CREATE TABLE store_cluster_memberships (

    membership_id BIGINT GENERATED ALWAYS AS IDENTITY,

    store_id INTEGER NOT NULL,

    clustering_version TEXT NOT NULL,

    cluster_id INTEGER NOT NULL,

    start_date DATE NOT NULL,

    end_date DATE,

    CONSTRAINT pk_store_cluster_memberships
        PRIMARY KEY (membership_id),

    CONSTRAINT fk_memberships_store
        FOREIGN KEY (store_id)
        REFERENCES stores (store_id),

    CONSTRAINT fk_memberships_cluster
        FOREIGN KEY (clustering_version, cluster_id)
        REFERENCES store_clusters (clustering_version, cluster_id),

    CONSTRAINT chk_memberships_dates
        CHECK (
            end_date IS NULL
            OR end_date > start_date
        ),

    CONSTRAINT ex_memberships_no_overlap
        EXCLUDE USING gist (
            store_id WITH =,
            clustering_version WITH =,
            (daterange(start_date, end_date, '[)')) WITH &&
        )

);
