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

Expected: all 158 tests pass.

## Rebuild the database

`sql\bootstrap.sql` is run once per database. It installs `btree_gist`
in `public` and creates the shared `results` schema, so dropping a
scenario schema never removes them.

Each scenario uses its own PostgreSQL schema (default `s01`). The
numbered `sql\001_*.sql` to `008_*.sql` files and every file in
`sql\tests\` are schema-neutral: they run with `search_path` set to the
scenario schema. Use a new schema name for each scenario (`s01`, `s02`,
...).

Run `.\rebuild.ps1` from the project root. A full rebuild asks you to
type the database name, then the password. It drops and recreates the
database, runs `sql\bootstrap.sql`, creates the scenario schema, runs
`sql\001_*.sql` to `008_*.sql` in it, then runs all tests in
`sql\tests\`. It stops at the first failure. Use `-ShowOutput` to show
full output.

    .\rebuild.ps1 -Port 5433
    .\rebuild.ps1 -Port 5433 -SchemaOnly -Schema s02
    .\rebuild.ps1 -Port 5433 -CheckIsolation

`-SchemaOnly` adds one more scenario schema without dropping or
recreating the database and without running `sql\bootstrap.sql`. It
still asks for the password, and refuses if the schema already exists.
`-CheckIsolation` builds throwaway schemas `iso_check_a` and
`iso_check_b`, drops `iso_check_a`, and verifies that `btree_gist` and
`iso_check_b` still work, then drops `iso_check_b`.

PostgreSQL runs in Docker for local work, because Windows Smart App
Control blocks the unsigned `btree_gist.dll` in a Windows PostgreSQL
install.

One-time setup, with `YOUR_PASSWORD` as a placeholder that you must
replace with a password of letters and digits only:

    docker run --name stocksense-o -e 'POSTGRES_PASSWORD=YOUR_PASSWORD' -p 127.0.0.1:5433:5432 -v stocksense_o_pgdata:/var/lib/postgresql/data -d postgres:17

Add `-DbHost 127.0.0.1` if you see a `::1` connection error.

Later, use `docker start stocksense-o` and `docker stop stocksense-o`.

## Conventions

- Date ranges are half-open: `start_date` is included, `end_date` is
  excluded. `stores.closed_on` is the one exception (last trading day,
  included).
- Colour and size belong to SKUs only. They never enter the recipe hash.