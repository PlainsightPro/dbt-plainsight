{#-
    Logging, step 3 of 4 (only for dbt_plainsight_log_mode: hooks): put in the
    `pre-hook` of models, seeds and snapshots.

        models:
          +pre-hook: "{{ dbt_plainsight.log_node_start() }}"

    Needs log_run_start in on-run-start: it creates the tables. Without it the
    first hook fails on a missing table and the model fails.

    Returns one insert into fact_dbt_execution for the node that is about to
    run: status 'running', started_at now, the four flags no. dbt executes the
    returned statement. Returns an empty text when logging is off for this
    run, in mode run_end, and while dbt only parses.
-#}
{% macro log_node_start() %}
    {%- if not dbt_plainsight._log_enabled() or dbt_plainsight._log_mode() != 'hooks' or model is not defined -%}
        {{ return('') }}
    {%- endif -%}
    {%- set table_name = 'fact_dbt_execution' -%}
    {%- set ctx = dbt_plainsight._log_context(table_name) -%}
    {%- set facts = dbt_plainsight._empty_facts({
        'started_at': dbt_plainsight.utc_now(),
        'status': 'running',
        'thread_name': thread_id if thread_id is defined else none
    }) -%}
    {%- do facts.update({'dbt_batch_id': invocation_id}) -%}
    {%- set row = dbt_plainsight._log_row_literals(ctx, facts) -%}
    {%- do row.update({
        'dbt_batch_key': dbt_plainsight._log_batch_key(),
        'dbt_node_key': dbt_plainsight._log_node_key(model.unique_id)
    }) -%}
    {{ return(dbt_plainsight._log_insert(table_name, [row])[0]) }}
{% endmacro %}
