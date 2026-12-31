{#- Every key of an incremental table exists exactly once, the special members included. -#}
{%- set tables = [
    ['incremental__dim_plain', 'member_key'],
    ['incremental__dim_flag', 'member_key'],
    ['incremental__dim_wm', 'member_key'],
    ['incremental__dim_flag_wm', 'member_key'],
    ['incremental__dim_keylist', 'member_key'],
    ['incremental__dim_where', 'member_key'],
    ['dim_incremental_customer', 'incremental_customer_key'],
    ['incremental__fact', 'sale_key'],
    ['incremental__fact_norepair', 'sale_key']
] -%}
{% for t in tables %}
select
    cast('{{ t[0] }}' as {{ dbt_plainsight.type_sql('text(60)') }}) as table_name,
    {{ dbt_plainsight.cast_as(t[1], 'bigint') }} as key_value,
    count(*) as row_count
from {{ ref(t[0]) }}
group by {{ t[1] }}
having count(*) > 1
{% if not loop.last %}union all{% endif %}
{% endfor %}
