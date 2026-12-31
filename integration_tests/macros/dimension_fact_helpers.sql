{#- Helpers of the area dimension_fact. -#}

{#- The columns of the customer dimension, shared by dimension() and special_members(). -#}
{% macro dimension_fact__customer_columns() %}
    {{ return({
        'customer_id': 'text(50)',
        'full_name': {'type': 'text(10)', 'from': 'customer_name'},
        'country_name': {'type': 'text(100)', 'expr': "coalesce(country_name, 'Other')"},
        'segment': {'type': 'text(20)', 'not_applicable': "'Not set'", 'unknown': "'No segment'"},
        'is_vip': 'boolean',
        'visits': 'int',
        'credit_limit': 'decimal(19,4)',
        'birth_date': 'date',
        'created_at': 'datetime'
    }) }}
{% endmacro %}

{#- A seed read with typed columns: {'<column>': '<kind>'}. -#}
{% macro dimension_fact__typed(seed_name, columns) %}
    select
    {%- for name, kind in columns.items() %}
        {{ dbt_plainsight.cast_as(name, kind) }} as {{ name }}{{ ',' if not loop.last }}
    {%- endfor %}
    from {{ ref(seed_name) }}
{% endmacro %}

{#-
    Rows of actual that are not in expected, and the other way round, over the
    given columns. Written without a CTE and without order by.
-#}
{% macro dimension_fact__diff(actual, expected, column_names) %}
    {%- set cols = column_names | join(', ') -%}
    select {{ cols }} from (
        select {{ cols }} from {{ ref(actual) }}
        except
        select {{ cols }} from {{ ref(expected) }}
    ) actual_only
    union all
    select {{ cols }} from (
        select {{ cols }} from {{ ref(expected) }}
        except
        select {{ cols }} from {{ ref(actual) }}
    ) expected_only
{% endmacro %}

{#- The column names of a relation as one lower-case text, in table order. -#}
{% macro dimension_fact__column_list(model_name) %}
    {%- set relation = ref(model_name) -%}
    {%- set names = [] -%}
    {%- if execute -%}
        {%- for column in adapter.get_columns_in_relation(relation) -%}
            {%- do names.append(column.name | lower) -%}
        {%- endfor -%}
    {%- endif -%}
    {{ return("'" ~ names | join(',') ~ "'") }}
{% endmacro %}

{#- A number from a query, as text. -#}
{% macro dimension_fact__count_text(sql) %}
    {{ return('cast((' ~ sql ~ ') as ' ~ dbt_plainsight.type_sql('text(100)') ~ ')') }}
{% endmacro %}

{#- How many rows a generic test returns, as text. -#}
{% macro dimension_fact__failing_special(model_name) %}
    {{ return(dimension_fact__count_text(
        'select count(*) from (' ~ dbt_plainsight.test_special_members(model=ref(model_name), column_name='k') ~ ') t'
    )) }}
{% endmacro %}

{% macro dimension_fact__failing_share(model_name, max_percent=0, max_rows=none) %}
    {{ return(dimension_fact__count_text(
        'select count(*) from ('
        ~ dbt_plainsight.test_unknown_share(model=ref(model_name), column_name='k', max_percent=max_percent, max_rows=max_rows)
        ~ ') t'
    )) }}
{% endmacro %}

{#- A fixture model body: one key column k from a list of numbers; none for an empty table. -#}
{% macro dimension_fact__keys(values) %}
    {%- if values | length == 0 -%}
        select {{ dbt_plainsight.cast_as('1', 'bigint') }} as k where 1 = 0
    {%- else -%}
        {%- for value in values %}
        select {{ dbt_plainsight.cast_as(value | string, 'bigint') }} as k
        {{ 'union all' if not loop.last }}
        {%- endfor -%}
    {%- endif -%}
{% endmacro %}
