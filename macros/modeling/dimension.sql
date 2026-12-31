{#-
    A dimension of the star schema: the members of one business entity, one row
    per member, plus the two special members.

    The whole model file can be this one call:

        {{ dbt_plainsight.dimension(
            source  = ref('ads_customer'),
            key     = {'customer_key': 'customer_pk'},
            columns = {
                'customer_id':  'text(50)',
                'full_name':    {'type': 'text(200)', 'from': 'customer_name'},
                'country_name': {'type': 'text(100)', 'expr': "coalesce(country_name, 'Other')"}
            }
        ) }}

    Arguments
        source   a relation (ref, source), or a subquery in parentheses with an alias;
                 it is written directly after `from`
        key      {'<key column>': '<source column or expression>'}; cast to bigint.
                 The key is taken over from the source, it is not calculated here.
        columns  dict in output order; see docs/design.md, "Column specifications"
        where    a condition on the source: which members are in

    Result columns: the key, the columns, dbt_batch_id (the run that wrote the
    row; missing in the special members).

    Every source row is in, one row each: nothing is deduplicated.
    The macro sets no materialization; the project does (the standard: table).
-#}
{% macro dimension(source, key, columns, where=none) %}
    {%- set key_spec = dbt_plainsight._key_spec(key, 'dimension') -%}
    {%- set cols = dbt_plainsight._normalize_columns(columns, 'dimension') -%}
    {%- set names = [key_spec.name] + (cols | map(attribute='name') | list) + ['dbt_batch_id'] -%}
    {%- do dbt_plainsight._check_unique_names(names, 'dimension') -%}

    {%- set select_lines = ['        ' ~ dbt_plainsight.cast_as(key_spec.expression, 'bigint') ~ ' as ' ~ key_spec.name] -%}
    {%- for col in cols -%}
        {%- do select_lines.append('        ' ~ dbt_plainsight.cast_as(col.expression, col.kind) ~ ' as ' ~ col.name) -%}
    {%- endfor -%}
    {%- do select_lines.append('        ' ~ dbt_plainsight.audit_column()) -%}

    {%- set column_list = '        ' ~ names | join(',\n        ') -%}
    {%- set where_sql = dbt_plainsight._where(where) -%}

    {%- set sql -%}
with known_members as (

    select
{{ select_lines | join(',\n') }}
    from {{ source }}
    {{ where_sql }}

),

special_members as (

{{ dbt_plainsight.special_members(key, columns) }}

),

final as (

    select
{{ column_list }}
    from known_members

    union all

    select
{{ column_list }}
    from special_members

)

select * from final
    {%- endset -%}
    {{ return(sql) }}
{% endmacro %}
