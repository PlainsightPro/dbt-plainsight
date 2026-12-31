{#- Each member dimension has exactly one -1 and one -2 row, in every load. -#}
{%- set tables = ['incremental__dim_plain', 'incremental__dim_flag', 'incremental__dim_wm',
                  'incremental__dim_flag_wm', 'incremental__dim_keylist', 'incremental__dim_where'] -%}
{%- set selects = [] -%}
{%- for t in tables -%}
    {%- for k in [-1, -2] -%}
        {%- do selects.append(
            "select cast('" ~ t ~ "' as " ~ dbt_plainsight.type_sql('text(60)') ~ ") as table_name, "
            ~ k ~ " as special_key, (select count(*) from " ~ ref(t) ~ " where member_key = " ~ k ~ ") as row_count"
        ) -%}
    {%- endfor -%}
{%- endfor -%}
select table_name, special_key, row_count
from (
    {{ selects | join('\n    union all\n    ') }}
) s
where row_count <> 1
