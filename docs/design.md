# dbt_plainsight: design

This document records what the package does, why, and how each macro is meant
to behave. It is the specification the code and the tests are written against.
When code and document disagree, one of them is wrong: fix it and say which.

## 1. Purpose and scope

`dbt_plainsight` is a shared dbt package with two parts:

1. **A logging framework** that records every dbt run and every node it ran in
   three tables in the warehouse.
2. **Modelling macros** that generate dimensions, facts, date dimensions and a
   calendar according to one written standard, plus the building blocks those
   generators are made of.

Version 0.1.0 contains:

| Area | Macros |
| --- | --- |
| Building blocks | `surrogate_key_bigint`, `audit_column`, `batch_id`, `date_key`, `special_members`, `dimension_key`, `cast_as`, `type_sql` |
| Generators, full rebuild | `dimension`, `fact`, `date_dimension` |
| Generators, extensions | `dimension_history`, `dimension_incremental`, `fact_incremental` |
| Silver | `calendar` |
| Generic tests | `special_members`, `unknown_share`, `history_consistent` |
| Logging | `log_run_start`, `log_run_end`, `log_node_start`, `log_node_end` |

Out of scope for 0.1.0: working days and holidays in the calendar, a
relationships test (dbt has one), history kept inside a gold dimension itself,
retention or clean-up of the log tables, logging of `dbt source freshness`.

## 2. Adapters, versions and what has been tested

| Adapter | Status in 0.1.0 |
| --- | --- |
| dbt-duckdb | tested on every pull request, on dbt 1.9 and 1.12 |
| dbt-sqlserver (SQL Server 2019 and 2022) | tested on every pull request, on dbt 1.9 and 1.12 |
| dbt-fabric | written and reviewed, **not yet run on a real warehouse** |
| dbt-databricks | written and reviewed, **not yet run on a real warehouse** |

dbt Core 1.9 and later, below 2.0. SQL Server 2019 is the oldest T-SQL
platform, so T-SQL code avoids functions that only exist from 2022 on
(`generate_series`, `is distinct from`, `concat_ws`, `datetrunc`).

Running the Fabric and Databricks variants against real warehouses is an open
obligation. It needs a warehouse and credentials as repository secrets.

## 3. Package conventions

- **Name** `dbt_plainsight`. Macros are called as `dbt_plainsight.<macro>()`
  and carry no extra prefix.
- **No package dependencies.** Nothing from dbt_utils is needed, and on Fabric
  and SQL Server dbt_utils requires a shim package and dispatch settings.
- **Dispatch.** Every macro whose SQL differs per adapter goes through
  `adapter.dispatch` with the variants `default__` (raises "unsupported
  adapter"), `fabric__`, `sqlserver__`, `duckdb__`, `databricks__`. The two
  T-SQL variants call one shared `tsql__` implementation. Both are written out
  because dbt-sqlserver stopped inheriting from dbt-fabric in version 1.9.1.
- **Settings** are dbt vars with the prefix `dbt_plainsight_`. A var scoped to
  the package name is not used, because a macro called from a project model
  resolves vars in the scope of that model.
- **Macros that return SQL** end with `{{ return(...) }}` so that no stray
  whitespace enters the statement. Internal helpers start with an underscore.
- **License** MIT.

## 4. The standard the macros codify

The gold layer is a Kimball star schema, written in snake_case:

- A **dimension** `dim_<entity>` has one row per member. Its key is
  `<entity>_key`, a bigint taken over from the key the silver object already
  holds (`<entity>_pk`, calculated with the standard key).
- Every dimension holds two **special members**: "not applicable" with key
  `-1` and "unknown" with key `-2`.
- A **fact** `fact_<process>` has one row per event. A dimension key in a fact
  is never missing: it holds a member's key, `-1` or `-2`.
- A **date key** is the day as a whole number `yyyymmdd`. It is missing when
  the row has no such date. A date dimension has no special members.
- Every column has a fixed type and size.
- Every stored row carries **`dbt_batch_id`**, the invocation id of the dbt run
  that wrote it.
- In the standard itself every object is rebuilt completely at every load and
  gold keeps no history. The package adds history and incremental loading as
  separate macros (section 8), so the standard case stays simple.

## 5. Column kinds

The generators take a column's type as a portable kind:

| Kind | fabric / sqlserver | databricks | duckdb |
| --- | --- | --- | --- |
| `text(50)` | `varchar(50)` | `string` | `varchar` |
| `text` | `varchar(max)` | `string` | `varchar` |
| `int` | `int` | `int` | `integer` |
| `bigint` | `bigint` | `bigint` | `bigint` |
| `decimal(19,4)` | `decimal(19, 4)` | `decimal(19, 4)` | `decimal(19, 4)` |
| `float` | `float` | `double` | `double` |
| `date` | `date` | `date` | `date` |
| `datetime` | `datetime2(6)` | `timestamp` | `timestamp` |
| `boolean` | `bit` | `boolean` | `boolean` |

Anything else is passed through as a native type of the platform
(`nvarchar(100)`, `smallint`).

`text(n)` cuts a longer text off at `n` on every adapter. T-SQL counts bytes,
DuckDB and Databricks count characters; they only differ outside ASCII.

A yes/no expression must be written as `1` or `0`
(`case when ... then 1 else 0 end`), because T-SQL cannot cast a condition.

## 6. Building blocks

### `surrogate_key_bigint(field_list)`

The standard key. Each part is cast to text and upper-cased, a missing part
becomes `_surrogate_key_null_`, two or more parts are joined with `-`, the text
is hashed with SHA-256 and the first 7 bytes are read as a non-negative bigint.
The same text gives the same number on every adapter. The name and the values
are identical to the macro of the same name in the Plainsight dbt accelerators.

Limits: a part that is not a text is cast the way the platform does it, which
differs for dates, decimals and moments; SQL Server hashes the bytes of the
database collation, so use a UTF-8 collation for characters outside ASCII;
upper-casing of a few special characters (ß) differs per platform.

### `audit_column()` and `batch_id()`

`batch_id()` is the expression `cast('<invocation id>' as text(36))`.
`audit_column()` adds ` as dbt_batch_id`.

### `date_key(date_expression)`

`cast(year(d) * 10000 + month(d) * 100 + day(d) as int)`. Missing in, missing
out.

### `cast_as(expression, kind)` and `type_sql(kind)`

The cast and the native type name for a kind, per adapter.

### `special_members(key, columns)`

The two special members as SQL: two `select` statements without `from`, joined
with `union all`, first `-1` then `-2`. Columns and order are those of
`dimension()` for the same arguments. Per column the value follows from the
kind:

| Kind family | not applicable | unknown |
| --- | --- | --- |
| the key | `-1` | `-2` |
| text | `'N/A'` | `'UNK'` |
| number | `-1` | `-2` |
| boolean | no | no |
| date, datetime | `1900-01-01` | `1900-01-01` |
| `dbt_batch_id` | missing | missing |

A column can set its own values with `not_applicable` and `unknown` in its
specification.

### `dimension_key(member_key, not_applicable_when=none, unknown_when=none)`

For hand-written facts: the expression

```sql
case
    when <not_applicable_when> then cast(-1 as bigint)
    when <unknown_when> then cast(-2 as bigint)
    else coalesce(<member_key>, cast(-2 as bigint))
end
```

A `when` without a condition is left out.

### Column specifications

All generators take `columns` as a dict in output order. A value is either a
kind, or a dict:

```python
columns = {
    'customer_id':  'text(50)',                                   # same-named source column
    'full_name':    {'type': 'text(200)', 'from': 'customer_name'},   # renamed
    'country_name': {'type': 'text(100)',
                     'expr': "coalesce(country_name, 'Other')"},  # derived
    'segment':      {'type': 'text(20)', 'unknown': "'No segment'"}   # own special value
}
```

`from` and `expr` exclude each other. Expressions are evaluated against the
source only, before any join, so column names in them are never ambiguous.
An entry that is not one of these five stops the compilation.

A `key` argument is a dict with one entry, `{'<key column>': '<source column or
expression>'}`, or just a name when the source column is called the same.

The special values are cut off like any other text: a `text(2)` column holds
`N/` and `UN`. Give a text column at least three characters or its own values.

## 7. Generators, full rebuild

None of these sets a materialization. The project decides (the standard says
`table`), because a config set inside a macro overrides project configuration.

### `dimension(source, key, columns, where=none)`

- `source`: a relation (`ref(...)`, `source(...)`), or a subquery in parentheses with
  an alias (`"(select ... ) src"`). It is written directly after `from`. A generator
  starts its own `with` clause, so it cannot follow a CTE of the model; for
  preparation steps use an ephemeral model, which dbt turns into a CTE itself.
- `key`: `{'<key column>': '<source column or expression>'}`, cast to bigint.
- `where`: a condition on the source that says which members are in.

Result: the key, the columns, `dbt_batch_id`; one row per source row plus the
two special members. No deduplication: every source row is in.

### `fact(source, columns, dimensions=none, dates=none, key=none, where=none)`

- `key`: optional `{'<key column>': '<source column or expression>'}`, bigint.
- `dates`: `{'order_date_key': 'order_date'}`: each becomes a date key.
- `dimensions`: a list of lookups:

| Entry | Meaning |
| --- | --- |
| `key` | the name of the key column in the fact (required) |
| `dimension` | the dimension: a model name (the macro calls `ref`) or a relation (required) |
| `on` | `{'<source column or expression>': '<dimension column>'}`, or a list when the names are equal (required) |
| `dimension_key` | the key column of the dimension; default the dimension's name without `dim_`, plus `_key` |
| `not_applicable_when` | condition that gives `-1`; default: every `on` value of the row is missing; `false` switches the default off |
| `unknown_when` | condition that gives `-2` before a member is looked for |
| `as_of` | a date or moment of the row: look up the version of a history dimension valid then |
| `valid_from`, `valid_to` | validity columns of the history dimension; default `valid_from`, `valid_to` |

Rules of a lookup, in this order: not applicable gives `-1`; unknown gives
`-2`; a member found gives its key; anything else gives `-2`. Special members
are never matched (`<dimension key> >= 0`). The same dimension can be looked up
several times under different `key` names (role-playing). With several `on`
fields a member is found only when all of them match; all missing gives `-1`,
some missing gives `-2`. A code that is an empty text counts as filled. A
condition given as `not_applicable_when` replaces the default, it is not added
to it. A dimension that holds two rows for one code repeats the fact row.

With `as_of`: the version whose period holds the moment (from inclusive, to
exclusive); a missing `as_of` gives the current version; a filled code without
a version for that moment gives `-2`.

Result columns, in this order: the key, the dimension keys, the date keys, the
columns, `dbt_batch_id`.

### `date_dimension(role, source, columns=none, where=none)`

The calendar under one role. `calendar_date` becomes `<role>_date`, `date_key`
becomes `<role>_date_key`, every other column `<role>_<name>`; `dbt_batch_id`
keeps its name and is stamped by this run. No special members.

`columns` lists the calendar columns to take. Without it the macro reads the
column list of the calendar relation from the database, so the calendar must
exist when the model is compiled and `source` must be a relation. `dbt build`
compiles a model when it runs it, so the calendar is there; `dbt compile` on an
empty warehouse is not. `where` may use any column of the calendar, also one
that is not taken.

## 8. Generators, extensions

### `calendar(start_date, end_date, languages=none, fiscal_year_start_month=none, fiscal_year_label='end', relative=false, timezone='UTC', today=none)`

One row per day from `start_date` to `end_date`, both included. Names come from
lists inside the package, not from the database's language setting, so every
adapter returns identical rows.

Base columns: `date_key`, `calendar_date`, `calendar_year`, `semester_number`,
`quarter_number`, `quarter_name` (`Q1`), `year_quarter` (`2025-Q1`),
`month_number`, `month_name`, `month_name_short`, `year_month` (`2025-03`),
`year_month_number` (`202503`), `day_of_month`, `day_of_year`,
`weekday_number` (Monday = 1), `weekday_name`, `weekday_name_short`,
`iso_week_number`, `iso_year`, `iso_year_week` (`2025-W11`),
`first_day_of_week`, `first_day_of_month`, `last_day_of_month`, `is_weekend`.

- `languages`: each of `en`, `nl`, `fr`, `de` adds `month_name_<lang>`,
  `month_name_short_<lang>`, `weekday_name_<lang>`, `weekday_name_short_<lang>`.
  The unsuffixed name columns are always English.
- `fiscal_year_start_month` (1 to 12): adds `fiscal_year`,
  `fiscal_quarter_number`, `fiscal_month_number`. `fiscal_year_label` is `end`
  (named after the calendar year in which the fiscal year ends, the default)
  or `start`.
- `relative=true`: adds `relative_day`, `relative_week`, `relative_month`,
  `relative_quarter`, `relative_year` (0 = current, -1 = previous, 1 = next) and
  `is_current_day`, `is_current_week`, `is_current_month`,
  `is_current_quarter`, `is_current_year`. "Today" is the start of the dbt run
  in `timezone`, or the fixed date given as `today` (`'2025-03-15'`), which is
  meant for tests and reproducible reloads. These columns are only right when
  the calendar is rebuilt daily.

The last column is `dbt_batch_id`. The range holds at most 99,999 days. The rows
come from ten digits cross-joined five times, the weekday from the day's number
in the range, and the ISO week from the Thursday of the day's week, so no
adapter function decides a value.

### `dimension_history(source, key, columns, track, durable_key=none, where=none, valid_from='dbt_valid_from', valid_to='dbt_valid_to', valid_to_current=none)`

A type 2 dimension that is still rebuilt completely. The history itself lives
in the source: a dbt snapshot of the silver object, or any object with one row
per version and validity columns.

- `key`: `{'<key column>': '<member key of the source>'}`. The key column
  identifies one **version**.
- `durable_key`: the column that identifies the **member**, the same on all
  its versions. Default: the key column's name with `_key` replaced by
  `_durable_key`.
- `track`: the columns (by their name in the dimension) whose change opens a
  new version. Every other column is type 1 and shows the member's latest
  value on all versions. Source versions that differ only in type 1 columns
  are merged into one.
- `valid_from`, `valid_to`: the validity columns of the source.
  `valid_to_current`: the value the source uses for "still valid" when that is
  not a missing value.

Result columns: the key, the durable key, the columns, `valid_from`,
`valid_to`, `is_current`, `dbt_batch_id`.

Rules: a member's first version starts at `1900-01-01`; a later version starts
at the moment its first source version started; `valid_to` is the start of the
next version and missing on the last one, unless the source closed the member;
periods are from inclusive, to exclusive; `is_current` is true when `valid_to`
is missing. The key is the standard key of the durable key and the text of
`valid_from` in the fixed form `yyyy-mm-dd hh:mi:ss.ffffff`. The special
members have durable key `-1` and `-2`, start at `1900-01-01`, have no end and
are current.

### `dimension_incremental(source, key, columns, where=none, watermark=none, flag_deleted=false, key_list=none, key_list_key=none)`

A type 1 dimension that is merged instead of rebuilt. The macro sets
`materialized='incremental'` and `unique_key`; the strategy is the adapter's
default or the project's.

- A member that disappears from the source stays in the dimension.
- `flag_deleted=true` adds `is_deleted` and `deleted_at`. A member whose key is
  no longer in the key list gets `is_deleted` yes and the start of the run as
  `deleted_at`; a member that returns is reset. The key list is the source
  itself, or `key_list` (a relation) with `key_list_key` (its key column or
  expression) when the source only holds changed rows.
- `watermark`: a column of the dimension. After the first load only source
  rows with a higher value than the highest one stored are read, plus the
  members that are flagged deleted, so that a returning member is seen. A
  source row with a missing value there is only read by the first load or a
  full refresh.
- A load writes one row per key: a member it writes anyway is never flagged in
  the same load. The special members are written at every load and never
  flagged.

### `fact_incremental(source, key, watermark, columns, dimensions=[], dates={}, where=none, repair_unknown=true)`

A fact that is merged on its key. `key` and `watermark` are required;
`watermark` names a column of the fact. After the first load only source rows
with a higher watermark than the highest one stored are read. With
`repair_unknown` the load also re-reads the source rows whose stored fact row
holds `-2` in any dimension key and looks them up again; such a row is re-read
at every load while it keeps `-2`, so its `dbt_batch_id` moves with each run. A
source row with a missing watermark is only read by the first load or a full
refresh, and one that changes without a higher watermark is not seen. Rows
deleted in the source stay in the fact until a full refresh.

## 9. Generic tests

| Test | On | Passes when |
| --- | --- | --- |
| `special_members` | the key column of a dimension | exactly one row has `-1` and exactly one has `-2` |
| `unknown_share` | a dimension key column of a fact | the rows with `-2` are at most `max_percent` of all rows (default 0), or at most `max_rows` when that is given (it then replaces `max_percent`) |
| `history_consistent` | a history dimension (model level, argument `durable_key`) | per member the periods do not overlap and leave no gap, `valid_from` lies before `valid_to`, `is_current` agrees with `valid_to`, and exactly one version is current (`require_current=false` allows none) |

The tests are written without CTEs: dbt wraps a test in a subquery, and T-SQL
does not allow a CTE there. To prove that a test fails when it should, the
integration tests call the test macro as SQL inside a model
(`dbt_plainsight.test_<name>(model=..., ...)`) and count its rows.

## 10. Logging

### Tables

Three physical tables in one schema. All moments are UTC.

**`dim_dbt_batch`**, one row per dbt run: `dbt_batch_key` (standard key of
`dbt_batch_id`), `dbt_batch_id` (dbt's invocation id, text 36),
`external_run_id`, `project_name`, `environment`, `target_name`, `dbt_command`,
`selection`, `is_full_refresh`, `log_mode`, `dbt_version`, `package_version`,
`adapter_type`, `threads`, `started_at`, `ended_at`, `execution_seconds`,
`status` (`running`, `success`, `error`), `node_count`, `error_count`,
`warning_count`, `skipped_count`.

**`dim_dbt_node`**, one row per dbt node, overwritten when it changes:
`dbt_node_key` (standard key of `dbt_node_id`), `dbt_node_id` (dbt's
unique id), `node_name`, `resource_type`, `materialization`, `package_name`,
`database_name`, `schema_name`, `relation_name`, `file_path`, `tags`,
`first_seen_at`, `updated_at`.

**`fact_dbt_execution`**, one row per node per run: `dbt_batch_key`,
`dbt_node_key`, `dbt_batch_id`, `started_at`, `ended_at`, `execution_seconds`,
`status` (`running`, `success`, `error`, `fail`, `warn`, `pass`, `skipped`),
`is_success`, `is_error`, `is_warning`, `is_skipped`, `rows_affected`,
`failures`, `message` (cut off at 4000), `thread_name`.

The full command line and `--vars` are not stored: they can carry secrets.
`selection` holds only the selection flags that were given (`--select`,
`--exclude`, `--selector`).

A node's key is the standard key of its unique id cut to 500 characters, the
size of `dbt_node_id`, in the dimension, in the fact and in the hooks alike.

### Switching it on

Nothing is logged until the project adds the hooks:

```yaml
on-run-start:
  - "{{ dbt_plainsight.log_run_start() }}"
on-run-end:
  - "{{ dbt_plainsight.log_run_end(results) }}"

# only for dbt_plainsight_log_mode: hooks
models:
  +pre-hook:  "{{ dbt_plainsight.log_node_start() }}"
  +post-hook: "{{ dbt_plainsight.log_node_end() }}"
seeds:
  +pre-hook:  "{{ dbt_plainsight.log_node_start() }}"
  +post-hook: "{{ dbt_plainsight.log_node_end() }}"
snapshots:
  +pre-hook:  "{{ dbt_plainsight.log_node_start() }}"
  +post-hook: "{{ dbt_plainsight.log_node_end() }}"
```

### Settings

| Var | Default | Meaning |
| --- | --- | --- |
| `dbt_plainsight_log_mode` | `run_end` | `run_end` or `hooks` |
| `dbt_plainsight_log_environments` | `['accept', 'prod']` | the environments that write log rows |
| `dbt_plainsight_environment` | the target name | the name of this environment |
| `dbt_plainsight_log_schema` | `meta` | schema of the three tables |
| `dbt_plainsight_log_database` | the target database | database (catalog) of the three tables |
| `dbt_plainsight_external_run_id` | env var `DBT_PLAINSIGHT_EXTERNAL_RUN_ID`, else missing | the run id of an orchestrator |

### Behaviour

- Logging happens on `build`, `run`, `test`, `seed` and `snapshot`, never on
  `compile`, `parse`, `docs generate` or `run-operation`.
- A run in an environment that is not listed writes nothing and prints one
  line saying so.
- **Run start**: schema and tables are created when missing; the batch row is
  inserted with status `running`; nodes of the selection that are new are
  added to `dim_dbt_node`, changed ones are updated.
- **Mode `run_end`**: at run end one row per node result is inserted.
- **Mode `hooks`**: the pre-hook inserts the node's row with status `running`;
  the post-hook updates it to `success` with the end moment and the rows
  affected. At run end the package completes the log: rows still `running`
  get their real status and dbt's message, and nodes the hooks never saw
  (tests, skipped nodes) are inserted. Both modes therefore end with the same
  content.
- **Run end**, both modes: the tables are created when missing (so it also
  works without `log_run_start`), `dim_dbt_node` is brought up to date with the
  nodes in the results, and the batch row gets its end, status and counts. A
  batch row that does not exist is inserted complete. One line reports the
  number of nodes logged.
- Mode `hooks` needs all four hooks: the node hooks write into the tables that
  `log_run_start` creates.
- An invalid `dbt_plainsight_log_mode` stops dbt with a compiler error.
- Results without a node of their own (exposures, reported as `no-op` since
  dbt 1.10) are not logged.
- Hooks are also rendered while dbt parses; every macro does nothing unless
  `execute` is true.

### Safety

- All values are written as escaped, typed literals; a message is cut off at
  4000 characters. The schema name may hold only letters, digits and
  underscores; the database name no bracket, quote, semicolon or line break.
- An SQL error in a model's post-hook marks that model as failed, and an error
  in a run-start hook skips the run. The statements are therefore kept as
  simple as possible, and the tables are created before any thread starts. The
  principal needs the right to create the schema and the tables, or they must
  exist.
- **SQL Server, hooks mode.** The pre-hook insert runs inside the model's
  transaction, so each thread holds a lock on its own row until its model
  commits. Without an index the post-hook update of another thread would scan
  the table and wait on that lock, and two overlapping models would deadlock.
  `fact_dbt_execution` therefore gets a clustered index on (`dbt_batch_id`,
  `dbt_node_key`) on SQL Server, so that each update seeks its own row. CI runs
  hooks mode there with four threads.
- **Cost.** The statements are built with one template per column, computed
  once, and plain text operations per value: about half a second per 2,000
  nodes. A benchmark macro is in the test project (`logging__benchmark`).
- **Known risk, hooks mode on Fabric and Databricks.** Fabric Warehouse detects
  write conflicts per table: two threads that update different rows of
  `fact_dbt_execution` at the same time can conflict (error 24556). The Fabric
  variant of the post-hook retries inside the statement and gives up silently,
  leaving the row `running` for the run-end step to finish. On Databricks the
  table is created with deletion vectors so that updates of different rows do
  not conflict. Neither has been proven on a real warehouse. Mode `run_end`
  writes from one thread and has no such risk; it is the default.

## 11. Decisions

| # | Decision | Choice | Why |
| --- | --- | --- | --- |
| 1 | Package name | `dbt_plainsight`, no macro prefix | dbt already namespaces package macros |
| 2 | Cross-adapter | `adapter.dispatch`, one variant per adapter | idiomatic, overridable per project |
| 3 | Dependencies | none | nothing needed; avoids version pins and the T-SQL shim |
| 4 | Standard | the accelerator gold standard | newest, written out exactly, already used by the accelerators |
| 5 | Macro shape | one generator per case, on public building blocks | each macro has only the arguments its case needs; hand-written models can use the blocks |
| 6 | Column types | portable kinds, native types pass through | one definition means the same on four adapters |
| 7 | Run column | the run that wrote the row | needs nothing from the source, same meaning in every generator |
| 8 | Missing code in a lookup | `-1` by default | a missing code is not a failed lookup; keeps `-2` meaningful |
| 9 | History | dbt snapshot in silver, dimension rebuilt from it | dbt maintains the stateful part on all adapters; gold stays reproducible |
| 10 | What opens a version | chosen columns only | what the playbook prescribes; keeps version counts low |
| 11 | Open end of a version | missing, not a far-future date | as the playbook prescribes |
| 12 | Incremental dimension | keeps vanished members, optional flag and watermark | the one thing a rebuild cannot do |
| 13 | Incremental fact | merge by watermark, re-read rows holding `-2` | the fact heals itself without a full refresh |
| 14 | Calendar | fixed base, optional languages, fiscal year, relative periods | covers the usual needs without project-specific data |
| 15 | Fiscal year name | the year it ends, switchable | the more widespread convention |
| 16 | Log tables | three physical tables: batch, node, execution | a small star that reports can read directly |
| 17 | Log modes | `run_end` (default) or `hooks` | one cheap batch write, or live progress |
| 18 | Hooks mode storage | pre-hook inserts, post-hook updates | one physical row per node per run; chosen knowing the conflict risk on Fabric |
| 19 | Completing the log | the run-end step repairs and completes in hooks mode | the log must answer what failed and why |
| 20 | Switching on | explicit hook lines; `accept` and `prod` by default | no hidden behaviour; developer and CI runs stay out |
| 21 | Tests | DuckDB and SQL Server now, Fabric and Databricks later | no warehouse credentials available yet |
| 22 | License | MIT | chosen by the owner |

## 12. Risks and limits

- The Fabric and Databricks variants have not run on a real warehouse.
- Hooks mode can hit update conflicts on Fabric (section 10).
- Key values are equal across platforms for text parts in ASCII. Dates,
  decimals, moments and a few special characters render differently per
  platform; see `surrogate_key_bigint`.
- `date_dimension` without `columns` needs the calendar to exist at compile
  time.
- An incremental object keeps rows that were deleted in its source.
- The relative columns of the calendar depend on the day of the load.
- A snapshot version starts when the snapshot saw the change, not when it
  happened in the business; a fact dated before that moment finds the old
  version.
- A logging problem at run start (a missing right, an unreachable database)
  skips the run, because dbt skips a run whose start hook fails.
- The log moments are written as UTC text and cast by the database. Databricks
  reads such a text in the session time zone, so the session time zone must be
  UTC (its default) for the stored moments to be UTC.
- dbt-sqlserver 1.9 cannot load a seed whose decimal column holds an empty
  value; the test seeds type such columns as text. This concerns seeds in
  general, not the package's macros.
