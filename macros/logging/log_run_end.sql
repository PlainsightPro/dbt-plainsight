{#-
    Logging, step 2 of 4: put in `on-run-end`.

        on-run-end:
          - "{{ dbt_plainsight.log_run_end(results) }}"

    When logging is on for this run it makes sure the tables exist (so it also
    works when log_run_start is not wired), brings dim_dbt_node up to date with
    the nodes in `results`, writes the result of every node into
    fact_dbt_execution, and finishes the row of this run in dim_dbt_batch:
    ended_at, execution_seconds, status ('error' when any node failed or a test
    failed, else 'success') and the counts. If the row of this run does not
    exist, a complete one is inserted. It prints one line with the number of
    nodes logged.

    In mode run_end every result is inserted. In mode hooks the rows the hooks
    already wrote are completed: rows still 'running' get their real status
    and dbt's message, and nodes the hooks never saw (tests, skipped nodes) are
    inserted. Results without a node of their own (exposures, 'no-op') are not
    logged.

    Pass dbt's `results`. It runs its statements itself and returns an empty
    text.
-#}
{% macro log_run_end(results) %}
    {%- if not dbt_plainsight._log_enabled() -%}
        {{ return('') }}
    {%- endif -%}
    {%- do dbt_plainsight._log_create_tables() -%}

    {%- set logged = dbt_plainsight._logged_results(results) -%}
    {%- set nodes = [] -%}
    {%- for item in logged -%}
        {%- do nodes.append(item.node) -%}
    {%- endfor -%}
    {%- do dbt_plainsight._log_sync_nodes(nodes) -%}
    {%- do dbt_plainsight._log_write_results(logged) -%}

    {%- set final = dbt_plainsight._log_final(logged) -%}
    {%- set existing = run_query(
        'select count(*) from ' ~ dbt_plainsight._log_table('dim_dbt_batch')
        ~ ' where dbt_batch_id = ' ~ dbt_plainsight._lit_text(invocation_id, 'text(36)')
    ) -%}
    {%- if existing.rows[0][0] | int > 0 -%}
        {%- do run_query(dbt_plainsight._log_batch_finish(final)) -%}
    {%- else -%}
        {%- do dbt_plainsight._log_run(dbt_plainsight._log_insert('dim_dbt_batch', [dbt_plainsight._log_batch_row(final)])) -%}
    {%- endif -%}

    {{ log('dbt_plainsight: logged ' ~ (logged | length) ~ ' nodes', info=True) }}
    {{ return('') }}
{% endmacro %}
