{%- set rel = ref('foundation__audit_target') -%}
{%- set text50 = dbt_plainsight.type_sql('text(50)') -%}
{#- every case is a text: T-SQL does not mix types in a union -#}
{{ it__cases([
    ['batch_id_is_invocation_id',
        dbt_plainsight.batch_id(),
        dbt_plainsight.cast_as("'" ~ invocation_id ~ "'", 'text(36)')],
    ['batch_id_has_36_characters',
        'cast(len(' ~ dbt_plainsight.batch_id() ~ ') as ' ~ text50 ~ ')',
        "cast('36' as " ~ text50 ~ ")"],
    ['column_value_is_invocation_id',
        '(select cast(dbt_batch_id as ' ~ text50 ~ ') from ' ~ rel ~ ')',
        "cast('" ~ invocation_id ~ "' as " ~ text50 ~ ")"],
    ['column_is_named_dbt_batch_id',
        "(select cast(column_name as " ~ text50 ~ ") from information_schema.columns where table_schema = '" ~ rel.schema ~ "' and table_name = '" ~ rel.identifier ~ "')",
        "cast('dbt_batch_id' as " ~ text50 ~ ")"]
]) }}
