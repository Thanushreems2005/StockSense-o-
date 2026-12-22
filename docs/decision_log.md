# Decision Log

This log records project decisions and the reasons behind them.

| Date | Decision | Reason |
|---|---|---|
| 2026-12-16 | Local database runs in Docker (`postgres:17`), container name `stocksense-o`, host port `5433`, bound to `127.0.0.1`. | Smart App Control blocks `btree_gist.dll` on the Windows PostgreSQL install. |
| 2026-12-16 | Keep `btree_gist`: the "no overlapping cluster memberships" rule is part of the frozen v7 design. | The rule is required by the frozen design. |
| 2026-12-16 | Phase A step 3 scope: `batch_02` failures raise errors; constraint names are asserted only on risky tests; the five missing positive tests are added; break-it proof is only for tests changed or added in this step; PASS count must never drop below 77. | Keep the step focused and protect existing test coverage. |
| 2026-12-17 | One PostgreSQL schema per scenario (s01, s02, ...) in one database, plus a shared results schema; SQL files are schema-neutral and run with search_path; btree_gist and results are created once by sql/bootstrap.sql. | Cross-scenario queries need one database; dropping a scenario schema must not drop the extension (tested). |
| 2026-12-18 | Simulator spec saved as docs/simulator_spec.md (draft v2, all numbers provisional): Poisson-lognormal demand with a weekly profile, season 1 receipts = true demand x a factor, set B mirrors set A's types, truth schema unreadable by the engine role; data/ is not in git. | The spec must be reviewed and approved before any generator code is written. |
| 2026-12-18 | Simulator spec draft v3: week-11 stockout threshold stated as about 85%; season-1 receipts factor median about 1.07 (to be calibrated to about 20% early stockouts); price and optional cost per recipe added; open points added (true vs derived clusters, S08 tight-budget definition); roles engine_role, generator_role, evaluator_role approved. | Corrections found on review: the earlier season-1 median would have given about 45% early stockouts. |
| 2026-12-22 | Calibration check (tools/calibration_check.py, 100 worlds, seeds 5001-5100): season-1 factor median about 1.19; S01 planner factor median 1.30, sigma 0.15 (early-stockout rate 19.6-20.7% in seasons 2-7, about 24% dead stock); success rule is the per-season mean rate; open point added: what "last year" means for the baseline. | The spec's 1.07 assumed flat weekly weights; because the planner base is censored, lower factors let stockouts drift upward. |
| 2026-12-22 | Store count is a configuration option (default 60 for S01), with a size sweep; assortment mask added as an open point. | The system must work for brands of different sizes, not only 440 stores. |
