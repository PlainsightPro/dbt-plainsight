{#-
    The three log tables: their columns (one list per table, the single source
    for the DDL and for every insert), their names and their creation.
-#}

{#- The names of the three tables. -#}
{% macro _log_table_names() %}
    {{ return(['dim_dbt_batch', 'dim_dbt_node', 'fact_dbt_execution']) }}
{% endmacro %}

{#- Each column is [name, kind, nullable]. -#}
{% macro _log_columns(table_name) %}
    {%- if table_name == 'dim_dbt_batch' -%}
        {{ return([
            ['dbt_batch_key', 'bigint', false],
            ['dbt_batch_id', 'text(36)', false],
            ['external_run_id', 'text(200)', true],
            ['project_name', 'text(200)', true],
            ['environment', 'text(100)', true],
            ['target_name', 'text(100)', true],
            ['dbt_command', 'text(50)', true],
            ['selection', 'text(4000)', true],
            ['is_full_refresh', 'boolean', true],
            ['log_mode', 'text(20)', true],
            ['dbt_version', 'text(20)', true],
            ['package_version', 'text(20)', true],
            ['adapter_type', 'text(50)', true],
            ['threads', 'int', true],
            ['started_at', 'datetime', true],
            ['ended_at', 'datetime', true],
            ['execution_seconds', 'decimal(18,3)', true],
            ['status', 'text(20)', true],
            ['node_count', 'int', true],
            ['error_count', 'int', true],
            ['warning_count', 'int', true],
            ['skipped_count', 'int', true]
        ]) }}
    {%- elif table_name == 'dim_dbt_node' -%}
        {{ return([
            ['dbt_node_key', 'bigint', false],
            ['dbt_node_id', 'text(500)', false],
            ['node_name', 'text(250)', true],
            ['resource_type', 'text(50)', true],
            ['materialization', 'text(50)', true],
            ['package_name', 'text(250)', true],
            ['database_name', 'text(128)', true],
            ['schema_name', 'text(128)', true],
            ['relation_name', 'text(250)', true],
            ['file_path', 'text(500)', true],
            ['tags', 'text(2000)', true],
            ['first_seen_at', 'datetime', true],
            ['updated_at', 'datetime', true]
        ]) }}
    {%- elif table_name == 'fact_dbt_execution' -%}
        {{ return([
            ['dbt_batch_key', 'bigint', false],
            ['dbt_node_key', 'bigint', false],
            ['dbt_batch_id', 'text(36)', false],
            ['started_at', 'datetime', true],
            ['ended_at', 'datetime', true],
            ['execution_seconds', 'decimal(18,3)', true],
            ['status', 'text(20)', true],
            ['is_success', 'boolean', true],
            ['is_error', 'boolean', true],
            ['is_warning', 'boolean', true],
            ['is_skipped', 'boolean', true],
            ['rows_affected', 'bigint', true],
            ['failures', 'int', true],
            ['message', 'text(4000)', true],
            ['thread_name', 'text(100)', true]
        ]) }}
    {%- else -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight: unknown log table '" ~ table_name ~ "'.") }}
    {%- endif -%}
{% endmacro %}

{#- The kind of one column. -#}
{% macro _log_kind(table_name, column_name) %}
    {%- for column in dbt_plainsight._log_columns(table_name) -%}
        {%- if column[0] == column_name -%}
            {{ return(column[1]) }}
        {%- endif -%}
    {%- endfor -%}
    {{ exceptions.raise_compiler_error("dbt_plainsight: unknown log column '" ~ column_name ~ "'.") }}
{% endmacro %}

{#- The name of a log table as it is written in a statement. -#}
{% macro _log_table(table_name) %}
    {{ return(adapter.dispatch('_log_table', 'dbt_plainsight')(table_name)) }}
{% endmacro %}

{% macro default___log_table(table_name) %}
    {{ dbt_plainsight.unsupported_adapter('_log_table') }}
{% endmacro %}

{% macro fabric___log_table(table_name) %}
    {{ return(dbt_plainsight.tsql___log_table(table_name)) }}
{% endmacro %}

{% macro sqlserver___log_table(table_name) %}
    {{ return(dbt_plainsight.tsql___log_table(table_name)) }}
{% endmacro %}

{% macro tsql___log_table(table_name) %}
    {{ return('[' ~ dbt_plainsight._log_database() ~ '].[' ~ dbt_plainsight._log_schema() ~ '].[' ~ table_name ~ ']') }}
{% endmacro %}

{% macro duckdb___log_table(table_name) %}
    {{ return(dbt_plainsight._log_relation(table_name) ~ '') }}
{% endmacro %}

{% macro databricks___log_table(table_name) %}
    {{ return(dbt_plainsight._log_relation(table_name) ~ '') }}
{% endmacro %}

{% macro _log_relation(table_name) %}
    {{ return(api.Relation.create(
        database=dbt_plainsight._log_database(),
        schema=dbt_plainsight._log_schema(),
        identifier=table_name
    )) }}
{% endmacro %}

{#- The statement that creates one table when it is missing. -#}
{% macro _log_ddl(table_name) %}
    {{ return(adapter.dispatch('_log_ddl', 'dbt_plainsight')(table_name)) }}
{% endmacro %}

{% macro default___log_ddl(table_name) %}
    {{ dbt_plainsight.unsupported_adapter('_log_ddl') }}
{% endmacro %}

{% macro fabric___log_ddl(table_name) %}
    {{ return(dbt_plainsight.tsql___log_ddl(table_name)) }}
{% endmacro %}

{% macro sqlserver___log_ddl(table_name) %}
    {{ return(dbt_plainsight.tsql___log_ddl(table_name)) }}
{% endmacro %}

{% macro tsql___log_ddl(table_name) %}
    {%- set table = dbt_plainsight._log_table(table_name) -%}
    {{ return(
        "if object_id('" ~ table ~ "', 'U') is null begin create table " ~ table
        ~ ' (' ~ dbt_plainsight._log_column_ddl(table_name) ~ '); '
        ~ dbt_plainsight._log_index_ddl(table_name) ~ ' end'
    ) }}
{% endmacro %}

{% macro duckdb___log_ddl(table_name) %}
    {{ return(
        'create table if not exists ' ~ dbt_plainsight._log_table(table_name)
        ~ ' (' ~ dbt_plainsight._log_column_ddl(table_name) ~ ')'
    ) }}
{% endmacro %}

{% macro databricks___log_ddl(table_name) %}
    {{ return(
        'create table if not exists ' ~ dbt_plainsight._log_table(table_name)
        ~ ' (' ~ dbt_plainsight._log_column_ddl(table_name) ~ ")"
        ~ " using delta tblproperties ('delta.enableDeletionVectors' = 'true')"
    ) }}
{% endmacro %}

{#- `name type [not null]` for every column. -#}
{% macro _log_column_ddl(table_name) %}
    {%- set parts = [] -%}
    {%- for column in dbt_plainsight._log_columns(table_name) -%}
        {%- do parts.append(column[0] ~ ' ' ~ dbt_plainsight.type_sql(column[1]) ~ ('' if column[2] else ' not null')) -%}
    {%- endfor -%}
    {{ return(parts | join(', ')) }}
{% endmacro %}

{#- Creates the schema and the three tables when they are missing. -#}
{% macro _log_create_tables() %}
    {%- do adapter.create_schema(api.Relation.create(
        database=dbt_plainsight._log_database(),
        schema=dbt_plainsight._log_schema()
    )) -%}
    {%- for table_name in dbt_plainsight._log_table_names() -%}
        {%- do run_query(dbt_plainsight._log_ddl(table_name)) -%}
    {%- endfor -%}
{% endmacro %}

{#-
    An index for the table, written right after its create statement and so
    inside the same `if object_id(...) is null begin ... end` block.

    Why: in mode hooks the pre-hook insert of a model runs inside that model's
    transaction on SQL Server, so each thread holds a lock on its own row until
    its model commits. Without an index the post-hook update of another thread
    scans the whole table and waits on that lock, and two overlapping models
    deadlock each other (error 1205): a healthy model fails because of logging.
    A clustered index on (dbt_batch_id, dbt_node_key) lets each update seek its
    own row. Only SQL Server gets it: Fabric has no indexes, DuckDB and
    Databricks do not need one.
-#}
{% macro _log_index_ddl(table_name) %}
    {{ return(adapter.dispatch('_log_index_ddl', 'dbt_plainsight')(table_name)) }}
{% endmacro %}

{% macro default___log_index_ddl(table_name) %}
    {{ return('') }}
{% endmacro %}

{% macro sqlserver___log_index_ddl(table_name) %}
    {%- if table_name == 'fact_dbt_execution' -%}
        {{ return('create clustered index ix_fact_dbt_execution on ' ~ dbt_plainsight._log_table(table_name) ~ ' (dbt_batch_id, dbt_node_key);') }}
    {%- endif -%}
    {{ return('') }}
{% endmacro %}
