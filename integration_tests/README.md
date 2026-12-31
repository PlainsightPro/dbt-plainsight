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
  in the YAML file in `seeds/<area>/`, never in `dbt_project.yml`.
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

Where the expected value depends on the adapter (native type names, column
sizes), the model chooses it with `target.type`.

## Expected key values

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
