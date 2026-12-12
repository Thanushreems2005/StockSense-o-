# StockSense O

An explainable, pre-season, one-shot stock allocation system for a
440-store menswear franchise network. For every store and every style
(recipe) it recommends a quantity and explains the recommendation with
flags and reason codes.

Final-year project. The design is frozen (v7 Final); see `MY_Files/`.

## Status

Stage 1 (database foundation) is built but not finished. See the
project handoff guide for the open fixes. Next: make the database
rebuildable from the SQL files (Phase A, step 2).

## Project layout

| Path | What it is |
|---|---|
| `sql/` | Stage 1 table definitions (8 tables), plain `.sql` files |
| `sql/tests/` | SQL tests T-01 to T-38 (database rules), batches 01 to 05 |
| `src/recipe_hash.py` | Builds the recipe hash (contract version 1) |
| `src/loader_validation.py` | Loader checks L-01 to L-21 (data-quality rules run in Python) |
| `tests/` | pytest tests for the two modules above |
| `MY_Files/` | Design PDFs, ERD, workflow image, Stage 1 review |

## Requirements

- Python 3.13
- PostgreSQL 17 (database name: `stock_sense_o`)

## Run the Python tests

From the project root:

    python -m venv venv
    venv\Scripts\activate
    pip install -r requirements.txt
    python -m pytest -q

Expected: all 153 tests pass.

## Rebuild the database

Not yet automated. A numbered set of SQL files and a rebuild script
are the next step (Phase A, step 2). Until then the SQL files do not
fully recreate the database.

## Conventions

- Date ranges are half-open: `start_date` is included, `end_date` is
  excluded. `stores.closed_on` is the one exception (last trading day,
  included).
- Colour and size belong to SKUs only. They never enter the recipe hash.