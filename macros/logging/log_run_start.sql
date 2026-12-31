{#-
    Logging, step 1 of 4: put in `on-run-start`.

        on-run-start:
          - "{{ dbt_plainsight.log_run_start() }}"

    When logging is on for this run (see the settings of the logging
    framework in docs/design.md) it creates the schema and the three tables
    when they are missing, inserts the row of this run into dim_dbt_batch with
    status 'running', and adds the nodes of the selection to dim_dbt_node (new
    ones inserted, changed ones updated). Tables are created here, before any
    model thread starts, so that the hooks of the models never create them.

    When the command is one that is logged but the environment is not in
    dbt_plainsight_log_environments, it prints one line saying so and writes
    nothing. For every other command (compile, docs generate, ...) and while
    dbt only parses, it does nothing.

    It runs its statements itself and returns an empty text.
-#}
{% macro log_run_start() %}
    {%- if not dbt_plainsight._log_command() -%}
        {{ return('') }}
    {%- endif -%}
    {%- if not dbt_plainsight._log_enabled() -%}
        {{ log("dbt_plainsight: logging is off for environment '" ~ dbt_plainsight._environment() ~ "'", info=True) }}
        {{ return('') }}
    {%- endif -%}

    {%- do dbt_plainsight._log_create_tables() -%}
    {%- do dbt_plainsight._log_run(dbt_plainsight._log_insert('dim_dbt_batch', [dbt_plainsight._log_batch_row(none)])) -%}

    {%- set nodes = [] -%}
    {%- for node_id in (selected_resources or []) -%}
        {%- set node = graph.nodes.get(node_id) -%}
        {%- if node is not none -%}
            {%- do nodes.append(node) -%}
        {%- endif -%}
    {%- endfor -%}
    {%- do dbt_plainsight._log_sync_nodes(nodes) -%}
    {{ return('') }}
{% endmacro %}
