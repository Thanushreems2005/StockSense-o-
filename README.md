# StockSense O

An explainable, pre-season, one-shot stock allocation system for a
440-store menswear franchise network. For every store and every style
(recipe) it recommends a quantity and explains the recommendation with
flags and reason codes.

Startup project. The design is frozen (v7 Final); see `MY_Files/`.

## Status

Stage 1 is built; the SQL files now rebuild the database from
scratch.

## Project layout

| Path | What it is |
|---|---|
| `sql/` | Stage 1 table definitions (8 tables), numbered 001 to 008 in run order |
| `rebuild.ps1` | Rebuilds the database from scratch and runs the SQL tests |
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

Run `.\rebuild.ps1` from the project root. It asks you to type the
database name, then the password. It runs `sql\001_*.sql` to `008_*.sql`,
then every file in `sql\tests\`, and stops at the first failure. Use `-ShowOutput` to show full output.

PostgreSQL runs in Docker for local work, because Windows Smart App
Control blocks the unsigned `btree_gist.dll` in a Windows PostgreSQL
install.

One-time setup, with `YOUR_PASSWORD` as a placeholder that you must
replace with a password of letters and digits only:

    docker run --name stocksense-o -e 'POSTGRES_PASSWORD=YOUR_PASSWORD' -p 127.0.0.1:5433:5432 -v stocksense_o_pgdata:/var/lib/postgresql/data -d postgres:17

Then run:

    .\rebuild.ps1 -Port 5433

Add `-DbHost 127.0.0.1` if you see a `::1` connection error.

Later, use `docker start stocksense-o` and `docker stop stocksense-o`.

## Conventions

- Date ranges are half-open: `start_date` is included, `end_date` is
  excluded. `stores.closed_on` is the one exception (last trading day,
  included).
- Colour and size belong to SKUs only. They never enter the recipe hash.