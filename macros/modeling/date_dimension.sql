{#-
    A date dimension: the calendar under one role, so that a fact with several
    dates can be reported by each of them.

        {{ dbt_plainsight.date_dimension(role='order', source=ref('ads_date')) }}

    builds, from the calendar:
        date_key        ->  order_date_key
        calendar_date   ->  order_date
        <any other>     ->  order_<name>      (order_iso_week_number, ...)
        dbt_batch_id        the run that wrote the row

    A date dimension has no special members: a fact row without the date has a
    missing date key.

    Arguments
        role     lower-case word(s) joined by underscores: order, booking_period
        source   the calendar: a relation (ref, source), or a subquery in parentheses
                 with an alias
        columns  the calendar columns to take, in order. Without it the macro
                 reads the column list of the calendar from the database, so the
                 calendar must exist when this model is compiled, and the source
                 must be a relation.
        where    a condition on the calendar: which days are in

    The macro sets no materialization; the project does (the standard: table).
-#}
{% macro date_dimension(role, source, columns=none, where=none) %}
    {%- if role is not string or modules.re.match('^[a-z][a-z0-9_]*$', role) is none -%}
        {{ dbt_plainsight._fail(
            'date_dimension', "'role' must be lower-case letters, digits and underscores, got '" ~ role ~ "'."
        ) }}
    {%- endif -%}

    {%- if columns is none -%}
        {#- while dbt parses, only the dependency on the calendar matters -#}
        {%- if not execute -%}
            {{ return('select * from ' ~ source) }}
        {%- endif -%}
        {%- if source is string -%}
            {{ dbt_plainsight._fail(
                'date_dimension', "give 'columns' when the source is not a relation; its columns cannot be read from the database."
            ) }}
        {%- endif -%}
        {%- set columns = [] -%}
        {%- for column in adapter.get_columns_in_relation(source) -%}
            {%- do columns.append(column.name) -%}
        {%- endfor -%}
        {%- if columns | length == 0 -%}
            {{ dbt_plainsight._fail(
                'date_dimension',
                "the calendar " ~ source ~ " does not exist yet or has no columns. Build it first, or give 'columns'."
            ) }}
        {%- endif -%}
    {%- endif -%}

    {%- set source_lines = [] -%}
    {%- set final_lines = [] -%}
    {%- for name in columns -%}
        {%- set lower_name = name | lower -%}
        {%- if lower_name != 'dbt_batch_id' -%}
            {%- if lower_name == 'date_key' -%}
                {%- set new_name = role ~ '_date_key' -%}
            {%- elif lower_name == 'calendar_date' -%}
                {%- set new_name = role ~ '_date' -%}
            {%- else -%}
                {%- set new_name = role ~ '_' ~ lower_name -%}
            {%- endif -%}
            {%- do source_lines.append(name) -%}
            {%- do final_lines.append(name ~ ' as ' ~ new_name) -%}
        {%- endif -%}
    {%- endfor -%}
    {%- do final_lines.append(dbt_plainsight.audit_column()) -%}

    {%- set sql -%}
with calendar as (

    select
        {{ source_lines | join(',\n        ') }}
    from {{ source }}
    {{ dbt_plainsight._where(where) }}

),

final as (

    select
        {{ final_lines | join(',\n        ') }}
    from calendar

)

select * from final
    {%- endset -%}
    {{ return(sql) }}
{% endmacro %}
