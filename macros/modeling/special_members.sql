{#-
    The two special members every dimension holds: "not applicable" with key -1
    and "unknown" with key -2, for fact rows that have no member or whose
    member is not found.

    Returns two select statements without a from, joined with union all, first
    -1 then -2. The columns and their order are those of dimension() for the
    same arguments: the key, the columns, dbt_batch_id (missing).

    The value of a column follows from its kind (see special_value); a column
    can set its own with 'not_applicable' and 'unknown' in its specification.

    Usage, in a hand-written dimension:
        special_members as (
            {{ dbt_plainsight.special_members(
                key='customer_key',
                columns={'customer_id': 'text(50)', 'full_name': 'text(200)'}
            ) }}
        )
-#}
{% macro special_members(key, columns) %}
    {%- set key_spec = dbt_plainsight._key_spec(key, 'special_members') -%}
    {%- set cols = dbt_plainsight._normalize_columns(columns, 'special_members') -%}
    {%- set values = [dbt_plainsight._special_key_values(key_spec.name)] -%}
    {%- for col in cols -%}
        {%- do values.append(dbt_plainsight._special_column_values(col)) -%}
    {%- endfor -%}
    {%- do values.append(dbt_plainsight._special_batch_values()) -%}
    {{ return(dbt_plainsight._special_members_sql(values)) }}
{% endmacro %}


{#- Internal: a list of {'name', 'not_applicable', 'unknown'} as the two selects. -#}
{% macro _special_members_sql(values) %}
    {%- set selects = [] -%}
    {%- for member in ['not_applicable', 'unknown'] -%}
        {%- set lines = [] -%}
        {%- for value in values -%}
            {%- do lines.append('        ' ~ value[member] ~ ' as ' ~ value['name']) -%}
        {%- endfor -%}
        {%- do selects.append('    select\n' ~ lines | join(',\n')) -%}
    {%- endfor -%}
    {{ return(selects | join('\n    union all\n')) }}
{% endmacro %}

{% macro _special_key_values(name) %}
    {{ return({
        'name': name,
        'not_applicable': dbt_plainsight.cast_as('-1', 'bigint'),
        'unknown': dbt_plainsight.cast_as('-2', 'bigint')
    }) }}
{% endmacro %}

{% macro _special_column_values(col) %}
    {{ return({
        'name': col.name,
        'not_applicable': dbt_plainsight.cast_as(col.not_applicable, col.kind)
            if col.not_applicable is not none else dbt_plainsight.special_value(col.kind, 'not_applicable'),
        'unknown': dbt_plainsight.cast_as(col.unknown, col.kind)
            if col.unknown is not none else dbt_plainsight.special_value(col.kind, 'unknown')
    }) }}
{% endmacro %}

{#- The run column is missing in a special member, as the standard says. -#}
{% macro _special_batch_values() %}
    {%- set missing = dbt_plainsight.cast_as('null', 'text(36)') -%}
    {{ return({'name': 'dbt_batch_id', 'not_applicable': missing, 'unknown': missing}) }}
{% endmacro %}

{#- Internal: one fixed value for both members. -#}
{% macro _special_fixed_values(name, expression) %}
    {{ return({'name': name, 'not_applicable': expression, 'unknown': expression}) }}
{% endmacro %}
