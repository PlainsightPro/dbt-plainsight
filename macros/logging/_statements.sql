{#-
    Typed literals and the statements built from them. Every value that goes
    into a log statement passes through one of the _lit_ macros, so that the
    statement carries no untyped text or number.
-#}

{#- A text as a typed literal; cut off at the size of the kind. none is a typed null. -#}
{% macro _lit_text(value, kind) %}
    {%- if value is none -%}
        {{ return(dbt_plainsight.cast_as('null', kind)) }}
    {%- endif -%}
    {{ return(dbt_plainsight.cast_as(dbt_plainsight.string_literal(value | string), kind)) }}
{% endmacro %}

{#- A number as a typed literal. none is a typed null. -#}
{% macro _lit_number(value, kind) %}
    {%- if value is none -%}
        {{ return(dbt_plainsight.cast_as('null', kind)) }}
    {%- endif -%}
    {{ return(dbt_plainsight.cast_as(value | string, kind)) }}
{% endmacro %}

{#- Seconds with three decimals. -#}
{% macro _lit_seconds(value) %}
    {%- if value is none -%}
        {{ return(dbt_plainsight.cast_as('null', 'decimal(18,3)')) }}
    {%- endif -%}
    {{ return(dbt_plainsight.cast_as("'" ~ ('%.3f' | format(value | float)) ~ "'", 'decimal(18,3)')) }}
{% endmacro %}

{#- A yes/no value as a typed literal. none is a typed null. -#}
{% macro _lit_flag(value) %}
    {%- if value is none -%}
        {{ return(dbt_plainsight.cast_as('null', 'boolean')) }}
    {%- endif -%}
    {{ return(dbt_plainsight.cast_as("'1'" if value else "'0'", 'boolean')) }}
{% endmacro %}

{#- The text cut to the size of a text kind (in Jinja, before it is compared or written). -#}
{% macro _cut(value, kind) %}
    {%- if value is none -%}
        {{ return(none) }}
    {%- endif -%}
    {%- set size = dbt_plainsight.parse_type(kind).p1 -%}
    {%- if size and size != 'max' -%}
        {{ return((value | string)[:(size | int)]) }}
    {%- endif -%}
    {{ return(value | string) }}
{% endmacro %}

{#- The key of a text id, as an SQL expression. -#}
{% macro _log_key(text) %}
    {{ return(dbt_plainsight.surrogate_key_bigint([dbt_plainsight.string_literal(text)])) }}
{% endmacro %}

{#-
    `insert into t (columns) values (...), (...)` statements for a list of rows,
    at most 100 rows each. A row is a dict of column name to SQL expression
    and holds every column of the table. With unique_column the rows are
    written only when no row with that value exists yet:
    insert ... select ... from (values ...) as s (...) where not exists (...).
    Returns a list of statements.
-#}
{% macro _log_insert(table_name, rows, unique_column=none) %}
    {%- set table = dbt_plainsight._log_table(table_name) -%}
    {%- set names = [] -%}
    {%- for column in dbt_plainsight._log_columns(table_name) -%}
        {%- do names.append(column[0]) -%}
    {%- endfor -%}
    {%- set statements = [] -%}
    {%- for start in range(0, rows | length, 100) -%}
        {%- set tuples = [] -%}
        {%- for row in rows[start:start + 100] -%}
            {%- set values = [] -%}
            {%- for name in names -%}
                {%- do values.append(row[name]) -%}
            {%- endfor -%}
            {%- do tuples.append('(' ~ (values | join(', ')) ~ ')') -%}
        {%- endfor -%}
        {%- if unique_column is none -%}
            {%- do statements.append(
                'insert into ' ~ table ~ ' (' ~ (names | join(', ')) ~ ') values ' ~ (tuples | join(', '))
            ) -%}
        {%- else -%}
            {%- do statements.append(
                'insert into ' ~ table ~ ' (' ~ (names | join(', ')) ~ ') select s.' ~ (names | join(', s.'))
                ~ ' from (values ' ~ (tuples | join(', ')) ~ ') as s (' ~ (names | join(', ')) ~ ')'
                ~ ' where not exists (select 1 from ' ~ table ~ ' t where t.' ~ unique_column ~ ' = s.' ~ unique_column ~ ')'
            ) -%}
        {%- endif -%}
    {%- endfor -%}
    {{ return(statements) }}
{% endmacro %}

{#- `update t set a = x, b = y where <condition>`; assignments is a list of [column, expression]. -#}
{% macro _log_update(table_name, assignments, condition) %}
    {%- set parts = [] -%}
    {%- for assignment in assignments -%}
        {%- do parts.append(assignment[0] ~ ' = ' ~ assignment[1]) -%}
    {%- endfor -%}
    {{ return('update ' ~ dbt_plainsight._log_table(table_name) ~ ' set ' ~ (parts | join(', ')) ~ ' where ' ~ condition) }}
{% endmacro %}

{#- Runs a list of statements one by one. -#}
{% macro _log_run(statements) %}
    {%- for statement in statements -%}
        {%- do run_query(statement) -%}
    {%- endfor -%}
{% endmacro %}

{#-
    The statement of the post-hook update. Fabric Warehouse detects write
    conflicts per table, so there the update is retried inside the statement
    and never raises: a row left 'running' is finished at run end.
-#}
{% macro _log_guard_update(update_sql) %}
    {{ return(adapter.dispatch('_log_guard_update', 'dbt_plainsight')(update_sql)) }}
{% endmacro %}

{% macro default___log_guard_update(update_sql) %}
    {{ dbt_plainsight.unsupported_adapter('_log_guard_update') }}
{% endmacro %}

{% macro fabric___log_guard_update(update_sql) %}
    {{ return(
        'declare @attempt int = 0; while @attempt < 5 begin begin try ' ~ update_sql
        ~ '; set @attempt = 5; end try begin catch set @attempt = @attempt + 1; end catch end'
    ) }}
{% endmacro %}

{% macro sqlserver___log_guard_update(update_sql) %}
    {{ return(update_sql) }}
{% endmacro %}

{% macro duckdb___log_guard_update(update_sql) %}
    {{ return(update_sql) }}
{% endmacro %}

{% macro databricks___log_guard_update(update_sql) %}
    {{ return(update_sql) }}
{% endmacro %}
