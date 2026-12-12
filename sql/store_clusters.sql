-- StockSense O
-- Stage 1: Create store_clusters table

CREATE TABLE public.store_clusters (

    clustering_version TEXT NOT NULL,

    cluster_id INTEGER NOT NULL,

    cluster_name TEXT,

    definition_ref TEXT NOT NULL,

    definition_hash CHAR(64) NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT pk_store_clusters
        PRIMARY KEY (clustering_version, cluster_id)

);