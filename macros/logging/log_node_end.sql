{#-
    Logging, step 4 of 4 (only for dbt_plainsight_log_mode: hooks): put in the
    `post-hook` of models, seeds and snapshots.

        models:
          +post-hook: "{{ dbt_plainsight.log_node_end() }}"

    Needs log_run_start in on-run-start: it creates the tables. Without it the
    first hook fails on a missing table and the model fails.

    Returns one update of the row that log_node_start wrote for this node and
    this run (only while its status is still 'running'): ended_at now,
    execution_seconds, status 'success', is_success yes, and rows_affected when
    the adapter reports a number. A node that fails has no post-hook; its row
    is finished by log_run_end. On Fabric the update retries and never raises.
    Returns an empty text when logging is off, in mode run_end, and while dbt
    only parses.
-#}
{% macro log_node_end() %}
    {%- if not dbt_plainsight._log_enabled() or dbt_plainsight._log_mode() != 'hooks' or model is not defined -%}
        {{ return('') }}
    {%- endif -%}
    {%- set now = dbt_plainsight.timestamp_literal(dbt_plainsight.utc_now()) -%}

    {%- set rows_affected = none -%}
    {%- set loaded = load_result('main') -%}
    {%- if loaded is not none and loaded['response'] is defined -%}
        {%- set candidate = loaded['response'].rows_affected -%}
        {%- if candidate is number and candidate >= 0 -%}
            {%- set rows_affected = candidate | int -%}
        {%- endif -%}
    {%- endif -%}

    {%- set assignments = [
        ['ended_at', now],
        ['execution_seconds', dbt_plainsight.seconds_between('started_at', now)],
        ['status', dbt_plainsight._lit_text('success', 'text(20)')],
        ['is_success', dbt_plainsight._lit_flag(true)],
        ['rows_affected', dbt_plainsight._lit_number(rows_affected, 'bigint')]
    ] -%}
    {%- set update_sql = dbt_plainsight._log_update(
        'fact_dbt_execution', assignments,
        dbt_plainsight._fact_condition(model.unique_id) ~ " and status = " ~ dbt_plainsight._lit_text('running', 'text(20)')
    ) -%}
    {{ return(dbt_plainsight._log_guard_update(update_sql)) }}
{% endmacro %}
