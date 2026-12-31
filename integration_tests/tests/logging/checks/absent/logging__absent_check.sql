{#- The schema given as dbt_plainsight_log_schema must not exist at all. -#}
{{ logging__check([
    ['schema exists', 'x.schema_name',
        'from information_schema.schemata x where x.schema_name = ' ~ dbt_plainsight._lit_text(dbt_plainsight._log_schema(), 'text(200)')],
    ['table exists', 'x.table_name',
        'from information_schema.tables x where x.table_schema = ' ~ dbt_plainsight._lit_text(dbt_plainsight._log_schema(), 'text(200)')]
]) }}
