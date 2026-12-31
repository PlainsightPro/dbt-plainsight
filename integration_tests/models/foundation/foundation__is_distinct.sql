{%- set int_type = dbt_plainsight.type_sql('int') -%}
{%- set missing = 'cast(null as ' ~ int_type ~ ')' -%}
{%- set one = 'cast(1 as ' ~ int_type ~ ')' -%}
{%- set two = 'cast(2 as ' ~ int_type ~ ')' -%}
{%- set d = dbt_plainsight.is_distinct -%}
{#- A condition is turned into 1 or 0, T-SQL has no boolean value. -#}
{%- set cases = [] -%}
{%- for item in [
    ['missing_missing', missing, missing, 0],
    ['missing_one', missing, one, 1],
    ['one_missing', one, missing, 1],
    ['one_one', one, one, 0],
    ['one_two', one, two, 1]
] -%}
    {%- do cases.append([
        item[0],
        'case when ' ~ d(item[1], item[2]) ~ ' then 1 else 0 end',
        'cast(' ~ item[3] ~ ' as ' ~ int_type ~ ')'
    ]) -%}
{%- endfor -%}
{{ it__cases(cases) }}
