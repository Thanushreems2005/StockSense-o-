# Decision Log

This log records project decisions and the reasons behind them.

| Date | Decision | Reason |
|---|---|---|
| 2026-12-16 | Local database runs in Docker (`postgres:17`), container name `stocksense-o`, host port `5433`, bound to `127.0.0.1`. | Smart App Control blocks `btree_gist.dll` on the Windows PostgreSQL install. |
| 2026-12-16 | Keep `btree_gist`: the "no overlapping cluster memberships" rule is part of the frozen v7 design. | The rule is required by the frozen design. |
| 2026-12-16 | Phase A step 3 scope: `batch_02` failures raise errors; constraint names are asserted only on risky tests; the five missing positive tests are added; break-it proof is only for tests changed or added in this step; PASS count must never drop below 77. | Keep the step focused and protect existing test coverage. |
| 2026-12-17 | One PostgreSQL schema per scenario (s01, s02, ...) in one database, plus a shared results schema; SQL files are schema-neutral and run with search_path; btree_gist and results are created once by sql/bootstrap.sql. | Cross-scenario queries need one database; dropping a scenario schema must not drop the extension (tested). |
