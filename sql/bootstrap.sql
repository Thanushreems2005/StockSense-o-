-- Run ONCE per database, before any scenario schema exists.
-- btree_gist lives in public so dropping a scenario schema never removes it.
CREATE EXTENSION IF NOT EXISTS btree_gist SCHEMA public;
-- Shared schema for comparing scenarios.
CREATE SCHEMA IF NOT EXISTS results;
