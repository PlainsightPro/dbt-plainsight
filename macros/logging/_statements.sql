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

{#-
    What the hot loops need, computed once per table instead of once per value:
    for every column its family, its size, a template that turns a literal into
    a typed one (the placeholder __ps_value__ stands for the literal) and the
    typed missing value; the way this adapter escapes a quote and a backslash
    inside a text literal (found out by asking string_literal); and the
    template of the standard key.
-#}
{% macro _log_context(table_name) %}
    {%- set columns = {} -%}
    {%- for column in dbt_plainsight._log_columns(table_name) -%}
        {%- set t = dbt_plainsight.parse_type(column[1]) -%}
        {%- do columns.update({column[0]: {
            'family': t.family,
            'size': (t.p1 | int) if t.family == 'text' and t.p1 and t.p1 != 'max' else none,
            'decimals': (t.p2 | int) if t.base == 'decimal' and t.p2 else none,
            'template': dbt_plainsight.cast_as('__ps_value__', column[1]),
            'missing': dbt_plainsight.cast_as('null', column[1])
        }}) -%}
    {%- endfor -%}
    {%- set quote_literal = dbt_plainsight.string_literal("'") -%}
    {%- set backslash_literal = dbt_plainsight.string_literal('\\') -%}
    {{ return({
        'columns': columns,
        'quote': quote_literal[1:-1],
        'backslash': backslash_literal[1:-1],
        'key': dbt_plainsight.surrogate_key_bigint(['__ps_value__'])
    }) }}
{% endmacro %}

{#- A text as an SQL literal with the escaping of this adapter, using a context of _log_context. -#}
{% macro _log_quoted(ctx, text) %}
    {{ return("'" ~ ((text | string) | replace('\\', ctx.backslash) | replace("'", ctx.quote)) ~ "'") }}
{% endmacro %}

{#-
    The typed literals of one row. raw is a dict of column name to a plain
    value (text, number, bool, datetime or none); the result is a dict of
    column name to an SQL expression of the type of the column. One call per
    row, plain Jinja inside: this is the hot path of both modes.
-#}
{% macro _log_row_literals(ctx, raw) %}
    {%- set out = {} -%}
    {%- set columns = ctx.columns -%}
    {%- for name, value in raw.items() -%}
        {%- set c = columns[name] -%}
        {%- if value is none -%}
            {%- set literal = c.missing -%}
        {%- elif c.family == 'text' -%}
            {%- set s = value | string -%}
            {%- if c.size is not none -%}{%- set s = s[:c.size] -%}{%- endif -%}
            {%- set literal = c.template | replace('__ps_value__', "'" ~ (s | replace('\\', ctx.backslash) | replace("'", ctx.quote)) ~ "'") -%}
        {%- elif c.family == 'datetime' -%}
            {%- set moment = value.astimezone(modules.pytz.utc) if value.tzinfo is not none else value -%}
            {%- set literal = c.template | replace('__ps_value__', "'" ~ moment.strftime('%Y-%m-%d %H:%M:%S.%f') ~ "'") -%}
        {%- elif c.family == 'boolean' -%}
            {%- set literal = c.template | replace('__ps_value__', "'1'" if value else "'0'") -%}
        {%- elif c.decimals is not none -%}
            {%- set literal = c.template | replace('__ps_value__', ('%.' ~ c.decimals ~ 'f') | format(value | float)) -%}
        {%- else -%}
            {%- set literal = c.template | replace('__ps_value__', (value | int) | string) -%}
        {%- endif -%}
        {%- do out.update({name: literal}) -%}
    {%- endfor -%}
    {{ return(out) }}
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
