# dbt_plainsight

`dbt_plainsight` is a dbt package with two parts. The first is a logging framework: it records every dbt run,
and every node in it, in three tables in your warehouse. The second is a set of macros that generate
dimensions, facts, date dimensions and a calendar to one written standard, so that every star schema in every
project looks the same. Each generated model is a single macro call.

## Status

| Adapter | Status in 0.1.0 |
| --- | --- |
| dbt-duckdb | tested on every pull request, on dbt 1.9 and 1.12 |
| dbt-sqlserver (SQL Server 2019 and 2022) | tested on every pull request, on dbt 1.9 and 1.12 |
| dbt-fabric | written and reviewed, **not yet run on a real warehouse** |
| dbt-databricks | written and reviewed, **not yet run on a real warehouse** |

"Tested" means that the integration tests in this repository run every macro against that database and
compare the result with expected values.

The Fabric and Databricks variants have never run against a real warehouse. Fabric shares its T-SQL with SQL
Server, which is tested; Databricks has its own variants, which are not. Expect to find problems on both, and
run the integration tests against your own warehouse before you rely on them. SQL Server 2019 is the oldest
T-SQL platform supported, so the T-SQL code avoids functions that only exist from 2022 on.

## Install

Add the package to `packages.yml` and run `dbt deps`:

```yaml
packages:
  - git: "https://github.com/PlainsightPro/dbt-plainsight.git"
    revision: v0.1.0
```

The tag `v0.1.0` exists once the first version is released. Until then, use a branch name or a commit hash as
the `revision`.

The package needs dbt Core 1.9 or later, below 2.0. It needs no other package. Macros are called as
`dbt_plainsight.<macro>()`.

## The standard in short

The gold layer is a Kimball star schema, written in snake_case.

- A dimension `dim_<entity>` has one row per member. Its key is `<entity>_key`, a bigint taken over from the
  key the silver object already holds (`<entity>_pk`, calculated with `surrogate_key_bigint`).
- Every dimension holds two special members: "not applicable" with key `-1` and "unknown" with key `-2`.
- A fact `fact_<process>` has one row per event. A dimension key in a fact is never missing: it holds a
  member's key, `-1` or `-2`.
- A date key is the day as a whole number `yyyymmdd`. It is missing when the row has no such date. A date
  dimension has no special members.
- Every column has a fixed type and size.
- Every stored row carries `dbt_batch_id`, the invocation id of the dbt run that wrote it.
- Every object is rebuilt completely at every load, and gold keeps no history. History and incremental loading
  are separate macros, so the standard case stays simple.

The generators set no materialization, with two exceptions (`dimension_incremental` and `fact_incremental`);
the project decides.

## Quick start

This builds the smallest useful star: a calendar, a date dimension for one role, a dimension and a fact. Every
block below is one whole model file, named as in the lead-in. The sources are your own silver models (here
`ads_customer` and `ads_order`), each with a `<entity>_pk` column calculated with `surrogate_key_bigint` (see
the building blocks). Set `+materialized: table` for the gold models in `dbt_project.yml`.

`ads_date.sql` is the calendar, one row per day. It needs no source:

```sql
{{ dbt_plainsight.calendar(start_date='2020-01-01', end_date='2030-12-31') }}
```

`dim_order_date.sql` is the calendar under one role, here the order date. A fact with several dates gets one
such dimension per date:

```sql
{{ dbt_plainsight.date_dimension(role='order', source=ref('ads_date')) }}
```

`dim_customer.sql` is a dimension. `customer_id` is taken over as it is, `full_name` is a renamed source
column (`from`), `country_name` is derived (`expr`), and `segment` has its own text for the "unknown" member
(`unknown`):

```sql
{{ dbt_plainsight.dimension(
    source  = ref('ads_customer'),
    key     = {'customer_key': 'customer_pk'},
    columns = {
        'customer_id':  'text(50)',
        'full_name':    {'type': 'text(200)', 'from': 'customer_name'},
        'country_name': {'type': 'text(100)', 'expr': "coalesce(country, 'Other')"},
        'segment':      {'type': 'text(20)', 'unknown': "'No segment'"}
    }
) }}
```

`fact_sales.sql` is a fact. It has a key, two lookups in the same dimension (the customer who orders and the
customer who receives; the second names the key column of the dimension), two date keys and three columns:

```sql
{{ dbt_plainsight.fact(
    source = ref('ads_order'),
    key    = {'sales_key': 'order_pk'},
    dimensions = [
        {'key': 'customer_key', 'dimension': 'dim_customer',
         'on': {'customer_code': 'customer_id'}},
        {'key': 'ship_to_customer_key', 'dimension': 'dim_customer',
         'dimension_key': 'customer_key',
         'on': {'ship_to_code': 'customer_id'}}
    ],
    dates = {'order_date_key': 'order_date', 'ship_date_key': 'ship_date'},
    columns = {
        'order_number': {'type': 'text(20)', 'from': 'order_id'},
        'quantity':     'int',
        'net_amount':   {'type': 'decimal(19,4)', 'expr': 'quantity * unit_price'}
    }
) }}
```

`quickstart.yml` attaches the generic tests of the package, next to dbt's own tests. The `special_members`
test checks that the dimension holds both special members. `unknown_share` checks how many fact rows point to
"unknown". The `relationships` test is dbt's own and ignores missing date keys:

```yaml
version: 2

models:
  - name: dim_customer
    columns:
      - name: customer_key
        data_tests:
          - unique
          - not_null
          - dbt_plainsight.special_members

  - name: fact_sales
    columns:
      - name: customer_key
        data_tests:
          - dbt_plainsight.unknown_share:
              max_percent: 50
      - name: ship_to_customer_key
        data_tests:
          - dbt_plainsight.unknown_share:
              max_rows: 1
      - name: order_date_key
        data_tests:
          - relationships:
              to: ref('dim_order_date')
              field: order_date_key
```

Build everything with `dbt build`. On dbt 1.12 a test argument written directly under the test name gives a
deprecation warning that asks for an `arguments:` block; write `arguments:` and put the argument below it. On
dbt 1.9 only the form shown above works.

## Column kinds

The generators take the type of a column as a portable kind.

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

Anything else is passed through as a native type of the platform (`nvarchar(100)`, `smallint`).

Two rules:

- `text(n)` cuts a longer text off at `n` on every adapter. T-SQL counts bytes, DuckDB and Databricks count
  characters; they only differ outside ASCII.
- A yes/no expression must be written as `1` or `0` (`case when ... then 1 else 0 end`), because T-SQL cannot
  cast a condition.

### Column specifications

All generators take `columns` as a dict in output order. A value is a kind, or a dict with these entries:

| Entry | Meaning |
| --- | --- |
| `type` | the kind (required in a dict) |
| `from` | the source column to take, when its name differs |
| `expr` | an SQL expression over the source columns |
| `not_applicable` | this column's value in the special member with key `-1` |
| `unknown` | this column's value in the special member with key `-2` |

A kind alone means "the source column of the same name". `from` and `expr` exclude each other. Expressions are
evaluated against the source only, before any join, so a column name in them is never ambiguous. An entry that
is not in this table stops the compilation with a message that lists the allowed ones.

A `key` argument is a dict with one entry, `{'<key column>': '<source column or expression>'}`. When both
names are equal you can give just the name.

A `source` is a relation (`ref(...)`, `source(...)`), or a subquery in parentheses with an alias (`"(select
...) src"`). It is written directly after `from`. A generator starts its own `with` clause, so it cannot
follow a CTE of your model. For preparation steps, use an ephemeral model, which dbt turns into a CTE itself.

## Reference

### dimension

Generates a dimension: one row per source row, plus the two special members.

| Argument | Required or default | Meaning |
| --- | --- | --- |
| `source` | required | the source, see above |
| `key` | required | `{'<key column>': '<source column or expression>'}`; cast to bigint. The key is taken over from the source, not calculated |
| `columns` | required | the columns in output order |
| `where` | none | a condition on the source: which members are in |

Result columns: the key, the `columns`, `dbt_batch_id`.

Rules that matter:

- Every source row is in, one row each. Nothing is deduplicated.
- The special members come last in the result. Their values per column follow from the kind:

| Kind family | not applicable (`-1`) | unknown (`-2`) |
| --- | --- | --- |
| the key | `-1` | `-2` |
| text | `'N/A'` | `'UNK'` |
| number | `-1` | `-2` |
| boolean | no | no |
| date, datetime | `1900-01-01` | `1900-01-01` |
| `dbt_batch_id` | missing | missing |

A column can set its own values with `not_applicable` and `unknown`.

The quick start has an example with all four column forms. A subquery works as the source, and `where` filters
it. This source keeps only the customers with a country: `source = "(select * from " ~ ref('ads_customer') ~ "
where country is not null) src"`.

Limits: a special value is cut off like any other text. A `text(2)` column holds `N/` and `UN` in the special
members, so give a text column at least three characters, or set its own special values.

### fact

Generates a fact: one row per source row, with a key per dimension that is never missing.

| Argument | Required or default | Meaning |
| --- | --- | --- |
| `source` | required | the source |
| `columns` | required | the measures and attributes in output order |
| `dimensions` | none | the lookups, see below |
| `dates` | none | `{'<date key column>': '<source date column or expression>'}`; each becomes a date key |
| `key` | none | `{'<key column>': '<source column or expression>'}`; cast to bigint |
| `where` | none | a condition on the source: which rows are in |

Result columns, in this order: the key, the dimension keys, the date keys, the `columns`, `dbt_batch_id`.

A lookup is a dict:

| Entry | Required or default | Meaning |
| --- | --- | --- |
| `key` | required | the name of the key column in the fact |
| `dimension` | required | the dimension: a model name (the macro calls `ref`) or a relation |
| `on` | required | `{'<source column or expression>': '<dimension column>'}`, or a list of names when they are equal on both sides |
| `dimension_key` | the dimension's name without `dim_`, plus `_key` | the key column of the dimension |
| `not_applicable_when` | every `on` value of the row is missing | a condition that gives `-1`; `false` switches the default off |
| `unknown_when` | none | a condition that gives `-2` before a member is looked for |
| `as_of` | none | a date or moment of the row: look up the version of a history dimension that was valid then |
| `valid_from`, `valid_to` | `valid_from`, `valid_to` | the validity columns of the history dimension |

The rules of a lookup, in this order:

1. When `not_applicable_when` is true, the key is `-1`. The default condition is "every `on` value of the row
   is missing", so a missing code gives `-1`, not `-2`: a missing code is not a failed lookup.
2. Otherwise, when `unknown_when` is true, the key is `-2`.
3. Otherwise, when a member is found, the key is the member's key.
4. Anything else gives `-2`.

The special members of a dimension are never matched (the lookup reads only rows with a key of `0` or more).
The same dimension can be looked up several times under different `key` names (role-playing). When `on` holds
several fields, a member is found only if all of them match.

With `as_of`, the lookup takes the version whose period holds the moment (from inclusive, to exclusive). A
missing `as_of` takes the current version. A filled code with no version for that moment gives `-2`. See
[dimension_history](#dimension_history).

A fact with the lookup entries that are not in the quick start. The first lookup sets its own conditions. The
second matches on an expression, passes the dimension as a relation, and switches the default "not applicable"
condition off, so a missing code gives `-2`:

```sql
{{ dbt_plainsight.fact(
    source = ref('ads_order'),
    dimensions = [
        {'key': 'customer_key', 'dimension': 'dim_customer',
         'on': {'customer_code': 'customer_id'},
         'not_applicable_when': "customer_code is null or customer_code = ''",
         'unknown_when': "customer_code = '?'"},
        {'key': 'ship_to_key', 'dimension': ref('dim_customer'),
         'dimension_key': 'customer_key',
         'on': {"upper(ship_to_code)": 'customer_id'},
         'not_applicable_when': false}
    ],
    dates = {'order_date_key': 'order_date'},
    columns = {'quantity': 'int'},
    where = "quantity > 0"
) }}
```

Limits: a fact without `key` has no key column. A dimension with two rows for one code duplicates the fact
rows that look it up.

### date_dimension

Generates the calendar under one role, so a fact with several dates can be reported by each of them.

| Argument | Required or default | Meaning |
| --- | --- | --- |
| `role` | required | lower-case letters, digits and underscores: `order`, `booking_period` |
| `source` | required | the calendar |
| `columns` | all calendar columns | the calendar columns to take, in order |
| `where` | none | a condition on the calendar: which days are in |

Result columns: `calendar_date` becomes `<role>_date`, `date_key` becomes `<role>_date_key`, every other
calendar column becomes `<role>_<name>`. `dbt_batch_id` keeps its name and is stamped by this run.

Rules that matter: there are no special members, so a fact row without the date has a missing date key.
Without `columns`, the macro reads the column list of the calendar from the database. The calendar must then
exist when the model is compiled, and `source` must be a relation. `dbt build` handles this, because it
compiles a model when it runs it. `dbt compile` on an empty warehouse fails until the calendar has been built;
give `columns` to avoid that.

Example with `columns` and `where`:

```sql
{{ dbt_plainsight.date_dimension(
    role    = 'delivery',
    source  = ref('ads_date'),
    columns = ['date_key', 'calendar_date', 'calendar_year', 'month_name'],
    where   = "calendar_year >= 2024"
) }}
```

### calendar

Generates a calendar: one row per day from `start_date` to `end_date`, both included. Names of months and
weekdays come from lists inside the package, not from the database's language setting, so every adapter
returns identical rows. It needs no source.

| Argument | Required or default | Meaning |
| --- | --- | --- |
| `start_date` | required | the first day, as text `'YYYY-MM-DD'` |
| `end_date` | required | the last day, as text `'YYYY-MM-DD'`; not before `start_date` |
| `languages` | none | a list out of `'en'`, `'nl'`, `'fr'`, `'de'` |
| `fiscal_year_start_month` | none | 1 to 12: adds the fiscal columns |
| `fiscal_year_label` | `'end'` | `'end'` names a fiscal year after the calendar year in which it ends, `'start'` after the year in which it starts |
| `relative` | `false` | `true` adds the relative columns |
| `timezone` | `'UTC'` | a time zone name (for example `Europe/Brussels`) in which "today" is read from the start of the dbt run |
| `today` | none | a fixed "today" as text `'YYYY-MM-DD'`, for tests and reproducible reloads; overrides `timezone` |

Base columns: `date_key`, `calendar_date`, `calendar_year`, `semester_number`, `quarter_number`,
`quarter_name` (`Q1`), `year_quarter` (`2025-Q1`), `month_number`, `month_name`, `month_name_short`,
`year_month` (`2025-03`), `year_month_number` (`202503`), `day_of_month`, `day_of_year`, `weekday_number`
(Monday is 1), `weekday_name`, `weekday_name_short`, `iso_week_number`, `iso_year`, `iso_year_week`
(`2025-W11`), `first_day_of_week`, `first_day_of_month`, `last_day_of_month`, `is_weekend`. The unsuffixed
name columns are always English. The last column is always `dbt_batch_id`.

Optional columns, in this order after the base columns:

- `languages`: for each language `<lang>`, `month_name_<lang>`, `month_name_short_<lang>`,
  `weekday_name_<lang>`, `weekday_name_short_<lang>`.
- `fiscal_year_start_month`: `fiscal_year`, `fiscal_quarter_number`, `fiscal_month_number`. A fiscal year that
  starts in month 1 always gets the calendar year.
- `relative`: `relative_day`, `relative_week`, `relative_month`, `relative_quarter`, `relative_year` (0 is the
  current one, -1 the previous, 1 the next) and `is_current_day`, `is_current_week`, `is_current_month`,
  `is_current_quarter`, `is_current_year`.

The example uses every argument. Today is fixed, so the relative columns are the same at every load:

```sql
{{ dbt_plainsight.calendar(
    start_date              = '2024-01-01',
    end_date                = '2026-12-31',
    languages               = ['nl', 'fr'],
    fiscal_year_start_month = 7,
    fiscal_year_label       = 'start',
    relative                = true,
    timezone                = 'Europe/Brussels',
    today                   = '2025-03-15'
) }}
```

Limits: the range holds at most 99,999 days. The relative columns are only right when the calendar is rebuilt
daily. Working days and holidays are not part of the calendar.

### dimension_history

Generates a type 2 dimension that is still rebuilt completely: one row per version of a member. The history
itself lives in the source, which is a dbt snapshot of the silver object, or any object with one row per
version and validity columns.

| Argument | Required or default | Meaning |
| --- | --- | --- |
| `source` | required | the snapshot or versioned object |
| `key` | required | `{'<key column>': '<member key of the source>'}`; the key column identifies one version, and is what facts hold |
| `columns` | required | the columns in output order |
| `track` | required | the columns, by their name in the dimension, whose change opens a new version; every other column is type 1 |
| `durable_key` | the key column with `_key` replaced by `_durable_key` | the column that identifies the member, the same on all its versions |
| `where` | none | a condition on the source |
| `valid_from`, `valid_to` | `dbt_valid_from`, `dbt_valid_to` | the validity columns of the source |
| `valid_to_current` | none | the value, as an SQL expression, that the source uses for "still valid" when that is not a missing value (dbt's `dbt_valid_to_current`) |

Result columns: the key, the durable key, the `columns`, `valid_from`, `valid_to`, `is_current`,
`dbt_batch_id`.

Rules that matter:

- A member's first version starts at `1900-01-01`, so every fact date finds a version. A later version starts
  when its first source version started.
- `valid_to` is the start of the next version, and missing on the last one unless the source closed the
  member. Periods are from inclusive, to exclusive. `is_current` is true when `valid_to` is missing.
- Only a change in a tracked column opens a version. Other columns show the member's latest value on all
  versions, and source versions that differ only in those are merged.
- The key is the standard key of the durable key and the text of `valid_from` (`yyyy-mm-dd hh:mi:ss.ffffff`),
  so a rebuild gives the same keys.
- The special members have durable key `-1` and `-2`, start at `1900-01-01`, have no end and are current.

The history comes from a dbt snapshot. Define it in YAML (in your `snapshots` folder), with the `check`
strategy over the columns you want to follow, on a silver model that carries the member key:

```yaml
snapshots:
  - name: salesperson_snapshot
    relation: ref('ads_salesperson')
    config:
      unique_key: salesperson_pk
      strategy: check
      check_cols: [name, phone, region]
```

The dimension reads the snapshot. Here a change of `region` opens a new version; a change of `name` or `phone`
is overwritten on all versions:

```sql
{{ dbt_plainsight.dimension_history(
    source  = ref('salesperson_snapshot'),
    key     = {'salesperson_key': 'salesperson_pk'},
    track   = ['region'],
    columns = {
        'employee_id': 'text(20)',
        'name':        'text(100)',
        'phone':       'text(30)',
        'region':      'text(50)'
    }
) }}
```

A fact looks a version up with `as_of`, the date or moment of the row. The fact holds the key of the version
that was valid on the order date:

```sql
{{ dbt_plainsight.fact(
    source = ref('ads_order'),
    key    = {'sales_key': 'order_pk'},
    dimensions = [
        {'key': 'salesperson_key', 'dimension': 'dim_salesperson',
         'on': {'salesperson_code': 'employee_id'},
         'as_of': 'order_date'}
    ],
    dates   = {'order_date_key': 'order_date'},
    columns = {'quantity': 'int'}
) }}
```

The tests. `history_consistent` is a model-level test and needs the durable key. In the fact, `unknown_share`
without arguments allows no unknown rows.

```yaml
version: 2

models:
  - name: dim_salesperson
    data_tests:
      - dbt_plainsight.history_consistent:
          durable_key: salesperson_durable_key
    columns:
      - name: salesperson_key
        data_tests: [unique, dbt_plainsight.special_members]
```

Limits: a snapshot version starts when the snapshot saw the change, not when it happened in the business, so a
fact date before that moment finds the old version.

### dimension_incremental

Generates a type 1 dimension that is merged on its key instead of rebuilt, so a member that disappears from
the source stays in the dimension.

| Argument | Required or default | Meaning |
| --- | --- | --- |
| `source` | required | the source |
| `key` | required | `{'<key column>': '<source column or expression>'}`; cast to bigint |
| `columns` | required | the columns in output order |
| `where` | none | a condition on the source: which members are in |
| `watermark` | none | a column of the dimension (its name in `columns`); after the first load only source rows with a higher value than the highest one stored are read, plus the members that are flagged deleted |
| `flag_deleted` | `false` | adds `is_deleted` and `deleted_at` |
| `key_list` | the source | a relation that holds every current key, for a source that only holds changed rows; only with `flag_deleted` |
| `key_list_key` | the source expression of `key` | the key column or expression of `key_list` |

Result columns: the key, the `columns`, `is_deleted` and `deleted_at` when `flag_deleted` is set,
`dbt_batch_id` (the run that last wrote the row).

Rules that matter:

- The macro sets `materialized='incremental'` and `unique_key` itself. The incremental strategy is the
  adapter's default, or what your project sets.
- A member that is no longer in the key list stays. With `flag_deleted`, it gets `is_deleted` true and the
  start of the run as `deleted_at`. A member that returns is reset.
- A source row with a missing watermark value is only read by the first load or by a full refresh.
- The special members are in the table and are never flagged deleted.

The example flags deleted members and reads only changed rows after the first load:

```sql
{{ dbt_plainsight.dimension_incremental(
    source       = ref('ads_customer'),
    key          = {'client_key': 'customer_pk'},
    columns      = {
        'customer_id':   'text(50)',
        'customer_name': 'text(200)',
        'updated_at':    'datetime'
    },
    watermark    = 'updated_at',
    flag_deleted = true
) }}
```

On the first load the table is built from the whole source. At a later load, only changed and new rows are
read through the watermark. A member that is gone from the source gets `is_deleted` true. Rows that did not
change keep the `dbt_batch_id` of the run that wrote them.

Limits: a member is never removed. Only `dbt build --full-refresh` rebuilds the table.

### fact_incremental

Generates a fact that is merged on its key, so that after the first load only new or changed source rows are
read.

| Argument | Required or default | Meaning |
| --- | --- | --- |
| `source` | required | the source |
| `key` | required | `{'<key column>': '<source column or expression>'}`; the fact is merged on it |
| `watermark` | required | a column of the fact (its name in `columns`); after the first load only source rows with a higher value than the highest one stored are read |
| `columns` | required | the columns in output order |
| `dimensions`, `dates`, `where` | as for `fact` | |
| `repair_unknown` | `true` | also re-read the source rows whose stored fact row holds `-2` in any dimension key, and look them up again |

Result columns: as for `fact`. `dbt_batch_id` names the run that last wrote the row.

Rules that matter: the macro sets `materialized='incremental'` and `unique_key` itself. A member that arrives
after the fact rows that point to it is picked up at the next load without a full refresh, because those rows
hold `-2` and are read again. A source row with a missing watermark is only read by the first load or a full
refresh.

The example looks up the incremental dimension from above:

```sql
{{ dbt_plainsight.fact_incremental(
    source    = ref('ads_order'),
    key       = {'sales_key': 'order_pk'},
    watermark = 'changed_at',
    dimensions = [
        {'key': 'client_key', 'dimension': 'dim_client',
         'on': {'customer_code': 'customer_id'}}
    ],
    dates   = {'order_date_key': 'order_date'},
    columns = {
        'quantity':   'int',
        'changed_at': 'datetime'
    }
) }}
```

Limits: a row that is deleted in the source stays in the fact until a full refresh. A source row that changes
without a higher watermark is not seen.

### Building blocks

You can use these in hand-written models. The generators are made of them.

#### surrogate_key_bigint

`surrogate_key_bigint(field_list)` returns the expression of the standard key: a case-insensitive bigint that
is never negative. Each part is cast to text and put in upper case. A missing part becomes
`_surrogate_key_null_`. Two or more parts are joined with `-`. The text is hashed with SHA-256, and the first
7 bytes are read as a bigint. The same text gives the same number on every adapter. `field_list` is a list of
column names or SQL expressions, or one string; write a fixed text with its quotes, as in `"'erp'"`. Example,
a silver model:

```sql
select
    {{ dbt_plainsight.surrogate_key_bigint(["'erp'", 'customer_id']) }} as customer_pk,
    customer_id,
    customer_name,
    country,
    segment,
    updated_at
from {{ ref('erp_customers') }}
```

Limits: `'abc'` and `'ABC'` give the same key. A part that is not a text is cast the way the platform does it,
which differs for dates, decimals and moments, so pass text parts when keys must be equal across platforms.
SQL Server hashes the bytes of the database collation: use a UTF-8 collation for characters outside ASCII.
Upper-casing of a few characters (the German sharp s) differs per platform. Any change to these rules would
change every key.

#### audit_column and batch_id

`batch_id()` is the expression `cast('<invocation id>' as text(36))`. `audit_column()` adds ` as dbt_batch_id`
to it. Put `audit_column()` as the last item of a select list in a hand-written model, so the row says which
run wrote it. The `dbt_batch_id` of a row is the same value that identifies the run in the log table
`dim_dbt_batch`.

#### date_key

`date_key(date_expression)` returns `cast(year(d) * 10000 + month(d) * 100 + day(d) as int)`. A missing date
gives a missing key.

#### special_members

`special_members(key, columns)` returns the two special members as SQL: two `select` statements without
`from`, joined with `union all`, first `-1`, then `-2`. The columns and their order are those of `dimension()`
for the same arguments, so the result can be put straight after a `union all`. `from` and `expr` in `columns`
are ignored. The values are those of the table under [dimension](#dimension).

A hand-written dimension that uses it, with the run column of the known members:

```sql
with known_members as (

    select
        {{ dbt_plainsight.surrogate_key_bigint(["'erp'", 'country']) }} as country_key,
        {{ dbt_plainsight.cast_as('country', 'text(10)') }} as country_code,
        {{ dbt_plainsight.audit_column() }}
    from {{ ref('ads_customer') }}
    where country is not null
    group by country

)

select * from known_members
union all
{{ dbt_plainsight.special_members(
    key     = 'country_key',
    columns = {'country_code': 'text(10)'}
) }}
```

#### dimension_key

`dimension_key(member_key, not_applicable_when=none, unknown_when=none)` is the expression for the key a fact
row holds for one dimension. It gives `-1` when `not_applicable_when` is true, `-2` when `unknown_when` is
true, the member's key when there is one, and `-2` otherwise. A condition you leave out is left out of the
expression. `member_key` is the key column of the left-joined dimension.

#### cast_as and type_sql

`cast_as(expression, kind)` converts an expression to a kind, and `type_sql(kind)` returns the native type
name of the active adapter for a kind. Both take a portable kind or a native type. `cast_as` cuts a text off
at its size.

A hand-written fact that uses `dimension_key`, `date_key`, `cast_as`, `type_sql` and `audit_column`. Note the
join condition `customer_key >= 0`: it keeps the special members out of the lookup:

```sql
select
    {{ dbt_plainsight.dimension_key(
        'customers.customer_key',
        not_applicable_when = 'sales.customer_code is null'
    ) }} as customer_key,
    {{ dbt_plainsight.date_key('sales.order_date') }} as order_date_key,
    {{ dbt_plainsight.cast_as('sales.quantity * sales.unit_price', 'decimal(19,4)') }} as net_amount,
    cast(null as {{ dbt_plainsight.type_sql('datetime') }}) as shipped_at,
    {{ dbt_plainsight.audit_column() }}
from {{ ref('ads_order') }} sales
left join {{ ref('dim_customer') }} customers
    on customers.customer_id = sales.customer_code
    and customers.customer_key >= 0
```

### Generic tests

Put these in YAML, in `data_tests:`.

#### special_members

On the key column of a dimension. It passes when exactly one row has key `-1` and exactly one has key `-2`. It
takes no arguments. See `dim_customer` in the quick start.

#### unknown_share

On a dimension key column of a fact. It passes when the rows with `-2` are at most `max_percent` of all rows,
or at most `max_rows` when that is given.

| Argument | Default | Meaning |
| --- | --- | --- |
| `max_percent` | `0` | the share of rows that may hold `-2`, in percent |
| `max_rows` | none | the number of rows that may hold `-2`; used instead of `max_percent` when given |

It fails with one row that shows the counts. A lookup that suddenly fails, or a dimension that is loaded too
late, shows up here. See `fact_sales` in the quick start.

#### history_consistent

On a history dimension, at model level. Per member, it checks that the periods do not overlap and leave no
gap, that `valid_from` lies before `valid_to`, that `is_current` agrees with `valid_to`, and that exactly one
version is current. It fails with one row per problem.

| Argument | Default | Meaning |
| --- | --- | --- |
| `durable_key` | required | the column that identifies the member |
| `valid_from`, `valid_to`, `is_current` | `valid_from`, `valid_to`, `is_current` | the names of the history columns |
| `require_current` | `true` | every member must have a current version; `false` allows none |

See `dim_salesperson` under [dimension_history](#dimension_history).

## Logging

The logging framework records every run in three tables: one row per run, one row per node, and one row per
node per run. Reports can read them directly. All moments are UTC.

Nothing is logged until you add the hooks. Logging happens on `build`, `run`, `test`, `seed` and `snapshot`,
never on `compile`, `parse`, `docs generate` or `run-operation`. Results without a node of their own
(exposures, reported as `no-op` since dbt 1.10) are not logged.

### The tables

All three tables live in one schema (default `meta`). The package creates them when they are missing.

`dim_dbt_batch` holds one row per dbt run. Columns, in order:

- `dbt_batch_key` (bigint): the standard key of `dbt_batch_id`.
- `dbt_batch_id` (text(36)): dbt's invocation id.
- `external_run_id` (text(200)): the run id of an orchestrator.
- `project_name` (text(200)), `environment` (text(100)), `target_name` (text(100)).
- `dbt_command` (text(50)): `build`, `run` and so on. `selection` (text(4000)): the selection flags of the
  command.
- `is_full_refresh` (boolean), `log_mode` (text(20)): `run_end` or `hooks`.
- `dbt_version` (text(20)), `package_version` (text(20)), `adapter_type` (text(50)), `threads` (int).
- `started_at`, `ended_at` (datetime), `execution_seconds` (decimal(18,3)).
- `status` (text(20)): `running`, `success` or `error`.
- `node_count`, `error_count`, `warning_count`, `skipped_count` (int).

`dim_dbt_node` holds one row per dbt node. A row is overwritten when the node changes. Columns, in order:

- `dbt_node_key` (bigint): the standard key of `dbt_node_id`.
- `dbt_node_id` (text(500)): dbt's unique id.
- `node_name` (text(250)), `resource_type` (text(50)), `materialization` (text(50)), `package_name`
  (text(250)).
- `database_name`, `schema_name` (text(128)), `relation_name` (text(250)), `file_path` (text(500)), `tags`
  (text(2000)).
- `first_seen_at`, `updated_at` (datetime).

`fact_dbt_execution` holds one row per node per run. Columns, in order:

- `dbt_batch_key`, `dbt_node_key` (bigint): the keys to the two tables above.
- `dbt_batch_id` (text(36)).
- `started_at`, `ended_at` (datetime), `execution_seconds` (decimal(18,3)).
- `status` (text(20)): `running`, `success`, `error`, `fail`, `warn`, `pass` or `skipped`.
- `is_success`, `is_error`, `is_warning`, `is_skipped` (boolean).
- `rows_affected` (bigint), `failures` (int): the number of failing rows of a test.
- `message` (text(4000)): dbt's message, cut off at 4000.
- `thread_name` (text(100)).

The full command line and `--vars` are never stored, because they can carry secrets. `selection` holds only
the selection flags of the command (`--select`, `--exclude`, `--selector`).

### Switching it on

Add the two run hooks to `dbt_project.yml`. They are all that mode `run_end` needs. The node hooks only do
something in mode `hooks`; they return an empty statement otherwise, so you can leave them in. This is a
complete `dbt_project.yml` with the settings at their defaults and all hooks:

```yaml
name: my_project
version: '1.0.0'
profile: demo

vars:
  dbt_plainsight_log_mode: run_end
  dbt_plainsight_log_environments: ['accept', 'prod']
  dbt_plainsight_log_schema: meta

models:
  +materialized: table
  # only for dbt_plainsight_log_mode: hooks
  +pre-hook: "{{ dbt_plainsight.log_node_start() }}"
  +post-hook: "{{ dbt_plainsight.log_node_end() }}"

seeds:
  +pre-hook: "{{ dbt_plainsight.log_node_start() }}"
  +post-hook: "{{ dbt_plainsight.log_node_end() }}"

snapshots:
  +pre-hook: "{{ dbt_plainsight.log_node_start() }}"
  +post-hook: "{{ dbt_plainsight.log_node_end() }}"

on-run-start:
  - "{{ dbt_plainsight.log_run_start() }}"
on-run-end:
  - "{{ dbt_plainsight.log_run_end(results) }}"
```

Logging is off in an environment that is not listed in `dbt_plainsight_log_environments`; a run there writes
nothing and prints one line saying so. Developer and CI runs therefore stay out of the log by default. To log
a run of any other target, name its environment on the command line:

```bash
dbt build --vars '{dbt_plainsight_log_environments: [dev]}'
```

### Settings

The settings are dbt vars. Set them in `dbt_project.yml` under `vars:` or on the command line with `--vars`.

| Var | Default | Meaning |
| --- | --- | --- |
| `dbt_plainsight_log_mode` | `run_end` | `run_end` or `hooks`; any other value stops the run with an error |
| `dbt_plainsight_log_environments` | `['accept', 'prod']` | the environments that write log rows |
| `dbt_plainsight_environment` | the target name | the name of this environment |
| `dbt_plainsight_log_schema` | `meta` | the schema of the three tables |
| `dbt_plainsight_log_database` | the target database | the database (catalog) of the three tables |
| `dbt_plainsight_external_run_id` | the environment variable `DBT_PLAINSIGHT_EXTERNAL_RUN_ID`, else missing | the run id of an orchestrator |

### The two modes

Both modes do the same at the start and the end of a run. At run start (`log_run_start`), the schema and
tables are created when missing, before any thread starts. The batch row is inserted with status `running`,
and new nodes of the selection are added to `dim_dbt_node` (changed ones are updated). At run end
(`log_run_end`), the batch row gets its end, its status (`error` when any node errored or a test failed) and
its counts.

They differ in when the rows of `fact_dbt_execution` are written:

- Mode `run_end` (the default) writes one row per node result at run end, from one thread. It needs only the
  two run hooks.
- Mode `hooks` writes while the run goes on. The pre-hook of a model, seed or snapshot inserts its row with
  status `running`, and the post-hook updates it to `success` with the end moment and the rows affected. At
  run end the package completes the log: rows still `running` get their real status and dbt's message, and
  nodes the hooks never saw (tests, skipped nodes) are inserted. A node that fails has no post-hook, so run
  end finishes its row.

Both modes end with the same content. Choose `hooks` to see progress in the tables while a long run goes on.
It needs all four hooks: both run hooks and the node hooks on models, seeds and snapshots. To log in mode
`hooks`, with the run id of your orchestrator:

```bash
dbt build --vars '{dbt_plainsight_log_environments: [dev], dbt_plainsight_log_mode: hooks, dbt_plainsight_external_run_id: "pipeline-42"}'
```

### Requirements and risks

- Mode `hooks` needs all four hooks. The node hooks write into tables that `log_run_start` creates; without
  it the first pre-hook fails on a missing table, and the model with it.
- The principal that runs dbt needs the right to create the log schema and its tables, or they must exist
  already. An error in a run-start hook skips the whole run: that is how dbt treats such a hook.
- An SQL error in a model's post-hook marks that model as failed. The logging statements are therefore kept as
  simple as possible, and the tables are created before any thread starts.
- All values are written as escaped, typed literals, and a message is cut off at 4000 characters. The schema
  name may hold only letters, digits and underscores.
- On SQL Server the table `fact_dbt_execution` gets a clustered index on (`dbt_batch_id`, `dbt_node_key`), so
  that the updates of parallel threads each find their own row and cannot block each other. Mode `hooks` is
  tested there with four threads.
- Building the statements costs about half a second per 2,000 nodes.
- The moments are written as UTC text and cast by the database. Databricks reads such a text in the session
  time zone, so keep the session time zone at UTC, its default.
- Known risk, mode `hooks` on Fabric and Databricks: Fabric Warehouse detects write conflicts per table. Two
  threads that update different rows of `fact_dbt_execution` at the same time can conflict (error 24556). The
  Fabric variant of the post-hook retries inside the statement and gives up silently, leaving the row
  `running` for the run-end step to finish. On Databricks the table is created with deletion vectors so that
  updates of different rows do not conflict. Neither has been proven on a real warehouse. Mode `run_end`
  writes from one thread and has no such risk. Use it on Fabric and Databricks until you have tested `hooks`
  there.

### Queries

These run on DuckDB. They use the schema `meta`; change it to your `dbt_plainsight_log_schema`. On T-SQL,
replace `limit` by `top` and the date arithmetic by `dateadd`.

The nodes that failed in the latest run. A test that failed has the status `fail`, a model or seed that failed
has `error`:

```sql
select
    n.node_name,
    n.resource_type,
    e.status,
    e.failures,
    e.message
from meta.fact_dbt_execution e
join meta.dim_dbt_node n on n.dbt_node_key = e.dbt_node_key
join meta.dim_dbt_batch b on b.dbt_batch_key = e.dbt_batch_key
where b.started_at = (select max(started_at) from meta.dim_dbt_batch)
  and e.status in ('error', 'fail')
order by n.node_name
```

The slowest models of the last week, by average duration:

```sql
select
    n.node_name,
    count(*) as runs,
    avg(e.execution_seconds) as avg_seconds,
    max(e.execution_seconds) as max_seconds
from meta.fact_dbt_execution e
join meta.dim_dbt_node n on n.dbt_node_key = e.dbt_node_key
where n.resource_type = 'model'
  and e.started_at >= timezone('UTC', now()) - interval 7 day
group by n.node_name
order by avg_seconds desc
limit 10
```

All rows of a fact that were written by one run. The fact's `dbt_batch_id` joins to `dim_dbt_batch`. Here the
run is the latest successful one of the node `fact_sales`; replace the subquery by `b.dbt_batch_id =
'<invocation id>'` to take a specific run:

```sql
select f.*
from analytics.fact_sales f
join meta.dim_dbt_batch b on b.dbt_batch_id = f.dbt_batch_id
where b.dbt_batch_key = (
    select e.dbt_batch_key
    from meta.fact_dbt_execution e
    join meta.dim_dbt_node n on n.dbt_node_key = e.dbt_node_key
    where n.node_name = 'fact_sales'
      and e.status = 'success'
    order by e.started_at desc
    limit 1
)
```

## Things to know

- The Fabric and Databricks variants have not run on a real warehouse.
- Mode `hooks` can hit update conflicts on Fabric (see Logging).
- Key values are equal across platforms for text parts in ASCII. Dates, decimals, moments and a few special
  characters render differently per platform; see `surrogate_key_bigint`.
- `date_dimension` without `columns` needs the calendar to exist when the model is compiled.
- An incremental object keeps rows that were deleted in its source, until a full refresh.
- The relative columns of the calendar depend on the day of the load.
- The generators set no materialization, except the two incremental ones, which set `incremental`. A `config`
  inside a macro would override your project settings, so the project decides.
- A generator starts its own `with` clause, so it cannot follow a CTE of your model. Use an ephemeral model
  for preparation steps.
- A text kind cuts at its size, also in the special members (see `dimension`).
- Out of scope for 0.1.0: working days and holidays in the calendar, history kept inside a gold dimension
  itself, retention or clean-up of the log tables, logging of `dbt source freshness`.

## Developing and testing

The integration tests are a dbt project in `integration_tests/` that installs the package from the parent
folder and tests every macro on a real database. Each test model returns rows of `(case_name, actual,
expected)`, and a test per model fails on any row where the two differ.

To run them on DuckDB:

```bash
cd integration_tests
python -m venv .venv && . .venv/bin/activate
pip install -r requirements/duckdb-1.12.txt
./run_tests.sh duckdb
```

`DBT=/path/to/dbt ./run_tests.sh duckdb` uses another dbt executable. Use `requirements/duckdb-1.9.txt` to
test on dbt 1.9. The SQL Server tests need the Microsoft ODBC Driver 18 and a database with a UTF-8 collation
(`Latin1_General_100_CI_AS_SC_UTF8`); connection settings come from the variables
`DBT_PLAINSIGHT_SQLSERVER_HOST`, `_DATABASE`, `_USER` and `_PASSWORD`. `integration_tests/README.md` describes
the layout.

CI runs the tests on DuckDB and on SQL Server 2019 and 2022, on dbt 1.9 and 1.12, for every pull request. The
design document, `docs/design.md`, records what each macro does and why; it is the specification the code and
the tests are written against.

## License

MIT.

