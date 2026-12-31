{#- Case 8: every member has exactly one version from 1900-01-01, and it is current. -#}
{%- set int = dbt_plainsight.type_sql('int') -%}
{%- set dim = ref('history__snapshot_dimension') -%}
{%- set members = "(select cast(count(*) as " ~ int ~ ") from " ~ ref('history__snapshot_input') ~ ")" -%}
{{ it__cases([
    ['members',
     "(select cast(count(distinct item_durable_key) as " ~ int ~ ") from " ~ dim ~ " where item_durable_key >= 0)",
     members],
    ['versions',
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ " where item_durable_key >= 0)",
     members],
    ['from_1900',
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ " where item_durable_key >= 0 and " ~ dbt_plainsight.timestamp_text('valid_from') ~ " = '1900-01-01 00:00:00.000000')",
     members],
    ['no_end',
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ " where item_durable_key >= 0 and valid_to is null)",
     members],
    ['current',
     "(select cast(sum(cast(is_current as " ~ int ~ ")) as " ~ int ~ ") from " ~ dim ~ " where item_durable_key >= 0)",
     members]
]) }}
