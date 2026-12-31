{#- Column order of a member dimension: key, columns, [is_deleted, deleted_at,] dbt_batch_id. -#}
{%- set plain = 'member_key,member_name,status,updated_at,dbt_batch_id' -%}
{%- set flagged = 'member_key,member_name,status,updated_at,is_deleted,deleted_at,dbt_batch_id' -%}
{%- set expected = {
    'incremental__dim_plain': plain,
    'incremental__dim_wm': plain,
    'incremental__dim_flag': flagged,
    'incremental__dim_flag_wm': flagged,
    'incremental__dim_keylist': flagged,
    'incremental__dim_where': flagged
} -%}
{%- set bad = [] -%}
{%- for model, columns in expected.items() -%}
    {%- set relation = ref(model) -%}
    {%- if execute -%}
        {%- set found = adapter.get_columns_in_relation(relation) | map(attribute='name') | map('lower') | join(',') -%}
        {%- if found != columns -%}
            {%- do bad.append("select '" ~ model ~ "' as model_name, '" ~ found ~ "' as found_columns") -%}
        {%- endif -%}
    {%- endif -%}
{%- endfor -%}
{% if bad %}{{ bad | join(' union all ') }}{% else %}
select cast('none' as {{ dbt_plainsight.type_sql('text(60)') }}) as model_name, cast('none' as {{ dbt_plainsight.type_sql('text(200)') }}) as found_columns where 1 = 0
{% endif %}
