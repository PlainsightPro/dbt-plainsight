# Integration tests

A dbt project that installs the package from the parent folder (`packages.yml`:
`local: ../`) and tests its macros on a real database. DuckDB runs locally and
in CI; SQL Server 2019 and 2022 run in CI only.

## Run on DuckDB

```bash
python -m venv .venv && . .venv/bin/activate
pip install -r requirements/duckdb-1.12.txt     # or duckdb-1.9.txt
./run_tests.sh duckdb
```

`DBT=/path/to/dbt ./run_tests.sh duckdb` picks another dbt executable. The
database file is `target/integration_tests.duckdb`; set
`DBT_PLAINSIGHT_DUCKDB_PATH` to move it.

SQL Server needs the Microsoft ODBC Driver 18 and a database created with a
UTF-8 collation (`Latin1_General_100_CI_AS_SC_UTF8`). Connection settings come
from `DBT_PLAINSIGHT_SQLSERVER_HOST`, `_DATABASE`, `_USER` and `_PASSWORD`
(see `profiles.yml`); the GitHub Actions workflow shows a complete setup.

## Areas

`run_tests.sh` runs these scripts in order:

| Script | What it tests |
| --- | --- |
| `ci/000_parse.sh` | the project parses, and dbt has no remark on the macro documentation |
| `ci/010_foundation.sh` | `macros/utils` and `macros/keys` |
| `ci/020_dimension_fact.sh` | `dimension`, `fact`, `date_dimension`, `special_members`, `dimension_key`, and the tests `special_members` and `unknown_share` |
| `ci/030_calendar.sh` | `calendar`, against a reference written in Python |
| `ci/040_history.sh` | `dimension_history`, lookups with `as_of`, and the test `history_consistent` |
| `ci/050_incremental.sh` | `dimension_incremental` and `fact_incremental` over four loads |
| `ci/060_logging.sh` | the logging framework in both modes, eight scenarios |

## Layout

One area is:

| Path | Content |
| --- | --- |
| `models/<area>/` | models whose rows are `(case_name, actual, expected)` |
| `seeds/<area>/` | seeds, with their column types in a YAML file next to them |
| `tests/<area>/` | one singular test per case model |
| `ci/<NNN>_<area>.sh` | the dbt commands of the area |

Rules:

- Model, seed and test names start with the area (`foundation__keys`,
  `foundation__keys_check`), so areas never collide.
- `dbt_project.yml` is not edited when an area is added. Seed column types go
  in the YAML file in `seeds/<area>/`, never in `dbt_project.yml`. The one
  thing it holds beyond the paths is the wiring of the logging hooks, for the
  whole project; they stay silent unless a run switches logging on with
  `--vars`, which only the logging area does.
- `run_tests.sh <target>` runs `dbt deps`, then every `ci/*.sh` in name order
  with the target as its argument. Each script runs its own dbt commands with
  `--target "$1" --profiles-dir . --project-dir .`. A failing script fails the
  run.
- `macros/test_helpers.sql` holds helpers shared by all areas (prefix `it__`).

A case model builds its rows with `it__cases([[name, actual, expected], ...])`.
A test returns the rows where `dbt_plainsight.is_distinct('actual', 'expected')`
is true, so missing values compare correctly. Test SQL must run unchanged on
DuckDB and SQL Server 2019: no `||`, no `limit`, no boolean values, no
`is distinct from`, and types are written with `dbt_plainsight.type_sql(...)`.

Two more rules that CI taught:

- Every branch of a `union all` gives the same type per column. T-SQL does not
  mix a text and a number there; cast explicitly.
- A decimal seed column that holds an empty value is typed as text in the seeds
  YAML and converted in the model that reads it. dbt-sqlserver 1.9 loads a seed
  as one multi-row `VALUES` statement with parameters, and a missing value in a
  decimal column makes that statement fail (error 8115).

To prove that a generic test fails when it should, call the test macro as SQL
inside a model, `dbt_plainsight.test_<name>(model=ref('...'), ...)`, and compare
the number of rows it returns with the expected number.

Where the expected value depends on the adapter (native type names, column
sizes), the model chooses it with `target.type`.

## Expected values from reference scripts

Three scripts under `scripts/` calculate expected values independently of the
package, in plain Python, and write seeds: `expected_keys.py` (the standard
key), `expected_calendar.py` (every calendar column) and
`expected_history_keys.py` (history dimensions and their version keys). Run a
script again after changing its cases and commit the changed CSV files.

### Expected key values

The expected values of `surrogate_key_bigint` are not computed by the package:
`scripts/expected_keys.py` calculates them in plain Python (upper-case each
part, missing part becomes `_surrogate_key_null_`, join with `-`, SHA-256 of the
UTF-8 text, first 14 hex characters read as an integer) and writes
`seeds/foundation/foundation__expected_keys.csv`. To add a case, add it to
`CASES` in the script and to `models/foundation/foundation__keys.sql` under the
same name, then run

```bash
python scripts/expected_keys.py
```

and commit the changed CSV.
