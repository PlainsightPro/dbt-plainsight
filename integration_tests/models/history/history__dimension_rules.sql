{#- Cases 6, 9 and the audit column: keys, durable key, where, dbt_batch_id. -#}
{%- set int = dbt_plainsight.type_sql('int') -%}
{%- set dim = ref('history__dimension') -%}
{%- set version_key = dbt_plainsight.surrogate_key_bigint(
    ['member_durable_key', dbt_plainsight.timestamp_text('valid_from')]
) -%}
{{ it__cases([
    ['key_is_unique',
     "(select cast(count(distinct member_key) as " ~ int ~ ") from " ~ dim ~ ")",
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ ")"],
    ['durable_keys_are_source_member_keys',
     "(select cast(count(distinct member_durable_key) as " ~ int ~ ") from " ~ dim ~ " where member_durable_key >= 0)",
     "(select cast(count(distinct member_id) as " ~ int ~ ") from " ~ ref('history__source_versions') ~ ")"],
    ['durable_key_not_in_source',
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ " where member_durable_key >= 0 and member_durable_key not in (select member_id from " ~ ref('history__source_versions') ~ "))",
     "cast(0 as " ~ int ~ ")"],
    ['key_is_standard_key_of_durable_key_and_start',
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ " where member_durable_key >= 0 and member_key = " ~ version_key ~ ")",
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ " where member_durable_key >= 0)"],
    ['batch_id_on_members',
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ " where member_durable_key >= 0 and dbt_batch_id = '" ~ invocation_id ~ "')",
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ " where member_durable_key >= 0)"],
    ['batch_id_missing_on_special_members',
     "(select cast(count(*) as " ~ int ~ ") from " ~ dim ~ " where member_durable_key < 0 and dbt_batch_id is null)",
     "cast(2 as " ~ int ~ ")"],
    ['where_rows',
     "(select cast(count(*) as " ~ int ~ ") from " ~ ref('history__dimension_where') ~ ")",
     "cast(7 as " ~ int ~ ")"],
    ['where_other_members_are_out',
     "(select cast(count(*) as " ~ int ~ ") from " ~ ref('history__dimension_where') ~ " where member_durable_key >= 0 and member_durable_key not in (12, 13))",
     "cast(0 as " ~ int ~ ")"]
]) }}
