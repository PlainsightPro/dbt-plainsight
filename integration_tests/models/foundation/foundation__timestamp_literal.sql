{#- Compared as text in the fixed form of timestamp_text. -#}
{%- set dt = modules.datetime -%}
{%- set text30 = dbt_plainsight.type_sql('text(30)') -%}
{%- set moment = dt.datetime(2025, 3, 15, 10, 11, 12, 500000) -%}
{%- set plus_two = modules.pytz.FixedOffset(120) -%}
{%- set moment_tz = dt.datetime(2025, 3, 15, 12, 11, 12, 500000, tzinfo=plus_two) -%}
{%- set ts = dbt_plainsight.timestamp_literal -%}
{%- set tt = dbt_plainsight.timestamp_text -%}
{{ it__cases([
    ['half_second',     tt(ts(moment)),    "cast('2025-03-15 10:11:12.500000' as " ~ text30 ~ ")"],
    ['with_time_zone',  tt(ts(moment_tz)), "cast('2025-03-15 10:11:12.500000' as " ~ text30 ~ ")"],
    ['missing',         tt(ts(none)),      'cast(null as ' ~ text30 ~ ')'],
    ['same_value_typed',
        "cast(" ~ ts(moment) ~ " as " ~ dbt_plainsight.type_sql('datetime') ~ ")",
        dbt_plainsight.cast_as("'2025-03-15 10:11:12.500000'", 'datetime')]
]) }}
