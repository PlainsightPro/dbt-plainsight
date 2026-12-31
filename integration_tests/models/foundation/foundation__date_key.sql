{%- set date_type = dbt_plainsight.type_sql('date') -%}
{%- set int_type = dbt_plainsight.type_sql('int') -%}
{%- set d = dbt_plainsight.date_key -%}
{{ it__cases([
    ['regular_date', d("cast('2025-03-15' as " ~ date_type ~ ")"), 'cast(20250315 as ' ~ int_type ~ ')'],
    ['leap_day',     d("cast('2024-02-29' as " ~ date_type ~ ")"), 'cast(20240229 as ' ~ int_type ~ ')'],
    ['first_day',    d("cast('2025-01-01' as " ~ date_type ~ ")"), 'cast(20250101 as ' ~ int_type ~ ')'],
    ['missing_date', d("cast(null as " ~ date_type ~ ")"),         'cast(null as ' ~ int_type ~ ')']
]) }}
