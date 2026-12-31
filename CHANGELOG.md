# Changelog

All notable changes to this package are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## 0.1.0 (unreleased)

### Added

Building blocks:

- `surrogate_key_bigint`, the standard key: a case-insensitive, non-negative bigint from SHA-256, equal on every adapter for text parts.
- `audit_column` and `batch_id`, the `dbt_batch_id` column that names the run that wrote a row.
- `date_key`, the day as a whole number `yyyymmdd`.
- `special_members` and `dimension_key`, the two special members of a dimension (`-1`, `-2`) and the key a fact row holds for a dimension.
- `cast_as` and `type_sql`, with portable column kinds (`text(n)`, `int`, `bigint`, `decimal(p,s)`, `float`, `date`, `datetime`, `boolean`) that map to the native type of each adapter.

Generators:

- `dimension`, `fact` and `date_dimension`, rebuilt completely at every load.
- `calendar`, with English names and optional Dutch, French and German names, a fiscal year and relative periods.
- `dimension_history`, a type 2 dimension built from a dbt snapshot, and `as_of` lookups in `fact`.
- `dimension_incremental`, with optional deleted flags and a watermark.
- `fact_incremental`, merged on its key by a watermark, which looks up again the rows that hold `-2`.

Generic tests:

- `special_members`, `unknown_share` and `history_consistent`.

Logging:

- `log_run_start`, `log_run_end`, `log_node_start` and `log_node_end`, which write the tables `dim_dbt_batch`, `dim_dbt_node` and `fact_dbt_execution`.
- Two modes, `run_end` (the default) and `hooks`, and the settings `dbt_plainsight_log_mode`, `dbt_plainsight_log_environments`, `dbt_plainsight_environment`, `dbt_plainsight_log_schema`, `dbt_plainsight_log_database` and `dbt_plainsight_external_run_id`.

Support for dbt-duckdb and dbt-sqlserver (SQL Server 2019 and 2022), tested on every pull request on dbt 1.9 and 1.12, and for dbt-fabric and dbt-databricks.

### Known limits

- The dbt-fabric and dbt-databricks variants are written and reviewed but have not run on a real warehouse.
- Logging in mode `hooks` can hit write conflicts on Fabric; mode `run_end` has no such risk.
- Key values are equal across platforms for text parts in ASCII. Dates, decimals, moments and a few special characters render differently per platform.
- `date_dimension` without `columns` needs the calendar to exist when the model is compiled.
- An incremental dimension or fact keeps rows that were deleted in its source until a full refresh.
- The relative columns of the calendar depend on the day of the load.
- Not in this version: working days and holidays in the calendar, history kept inside a gold dimension, retention or clean-up of the log tables, and logging of `dbt source freshness`.
