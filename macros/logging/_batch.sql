{#-
    dim_dbt_batch and fact_dbt_execution: the rows and statements that the
    four public macros are made of.
-#}

{#- The selection of the run as text, built from the given parts only. Never the command line or --vars. -#}
{% macro _log_selection() %}
    {%- set parts = [] -%}
    {%- if invocation_args_dict is defined and invocation_args_dict -%}
        {%- for key in ['select', 'exclude', 'selector'] -%}
            {%- set value = invocation_args_dict.get(key) -%}
            {%- if value -%}
                {%- set text = value if value is string else (value | map('string') | join(' ')) -%}
                {%- do parts.append('--' ~ key ~ ' ' ~ text) -%}
            {%- endif -%}
        {%- endfor -%}
    {%- endif -%}
    {{ return((parts | join(' ')) if parts | length > 0 else none) }}
{% endmacro %}

{#- SQL expression of the key of the current run. -#}
{% macro _log_batch_key() %}
    {{ return(dbt_plainsight._log_key(invocation_id)) }}
{% endmacro %}

{#-
    The row of the current run as a dict of SQL expressions. `final` is none
    while the run is going (status running, end columns missing) or a dict
    with ended_at, seconds, status, node_count, error_count, warning_count,
    skipped_count.
-#}
{% macro _log_batch_row(final) %}
    {%- set table_name = 'dim_dbt_batch' -%}
    {%- set lit = dbt_plainsight._lit_text -%}
    {%- set full_refresh = flags.FULL_REFRESH if flags.FULL_REFRESH is defined else none -%}
    {%- set row = {
        'dbt_batch_key': dbt_plainsight._log_batch_key(),
        'dbt_batch_id': lit(invocation_id, 'text(36)'),
        'external_run_id': lit(dbt_plainsight._external_run_id(), 'text(200)'),
        'project_name': lit(project_name, 'text(200)'),
        'environment': lit(dbt_plainsight._environment(), 'text(100)'),
        'target_name': lit(target.name, 'text(100)'),
        'dbt_command': lit(flags.WHICH, 'text(50)'),
        'selection': lit(dbt_plainsight._cut(dbt_plainsight._log_selection(), 'text(4000)'), 'text(4000)'),
        'is_full_refresh': dbt_plainsight._lit_flag(full_refresh),
        'log_mode': lit(dbt_plainsight._log_mode(), 'text(20)'),
        'dbt_version': lit(dbt_version, 'text(20)'),
        'package_version': lit(dbt_plainsight._package_version(), 'text(20)'),
        'adapter_type': lit(target.type, 'text(50)'),
        'threads': dbt_plainsight._lit_number(target.threads, 'int'),
        'started_at': dbt_plainsight.timestamp_literal(run_started_at),
        'ended_at': dbt_plainsight.timestamp_literal(final.ended_at if final else none),
        'execution_seconds': dbt_plainsight._lit_seconds(final.seconds if final else none),
        'status': lit(final.status if final else 'running', 'text(20)'),
        'node_count': dbt_plainsight._lit_number(final.node_count if final else none, 'int'),
        'error_count': dbt_plainsight._lit_number(final.error_count if final else none, 'int'),
        'warning_count': dbt_plainsight._lit_number(final.warning_count if final else none, 'int'),
        'skipped_count': dbt_plainsight._lit_number(final.skipped_count if final else none, 'int')
    } -%}
    {{ return(row) }}
{% endmacro %}

{#- The statement that finishes the row of the current run. -#}
{% macro _log_batch_finish(final) %}
    {%- set row = dbt_plainsight._log_batch_row(final) -%}
    {%- set assignments = [] -%}
    {%- for name in ['ended_at', 'execution_seconds', 'status', 'node_count', 'error_count', 'warning_count', 'skipped_count'] -%}
        {%- do assignments.append([name, row[name]]) -%}
    {%- endfor -%}
    {{ return(dbt_plainsight._log_update(
        'dim_dbt_batch', assignments,
        'dbt_batch_id = ' ~ dbt_plainsight._lit_text(invocation_id, 'text(36)')
    )) }}
{% endmacro %}

{#-
    The facts of one result: plain values, not yet SQL. Moments come from the
    timing entry named execute, else compile.
-#}
{% macro _result_facts(result) %}
    {%- set status = (result.status | string | lower) -%}
    {%- set started = none -%}
    {%- set ended = none -%}
    {%- set picked = [] -%}
    {%- for wanted in ['execute', 'compile'] -%}
        {%- for entry in (dbt_plainsight._node_value(result, 'timing') or []) -%}
            {%- if picked | length == 0 and dbt_plainsight._node_value(entry, 'name') == wanted
                   and dbt_plainsight._node_value(entry, 'started_at') is not none -%}
                {%- do picked.append(entry) -%}
            {%- endif -%}
        {%- endfor -%}
    {%- endfor -%}
    {%- if picked | length > 0 -%}
        {%- set started = dbt_plainsight._node_value(picked[0], 'started_at') -%}
        {%- set ended = dbt_plainsight._node_value(picked[0], 'completed_at') -%}
    {%- endif -%}

    {%- set rows = dbt_plainsight._node_value(dbt_plainsight._node_value(result, 'adapter_response'), 'rows_affected') -%}
    {%- if rows is not number or rows < 0 -%}
        {%- set rows = none -%}
    {%- endif -%}
    {%- set message = dbt_plainsight._node_value(result, 'message') -%}

    {{ return({
        'status': status,
        'is_success': status in ['success', 'pass'],
        'is_error': status in ['error', 'fail', 'runtime error'],
        'is_warning': status == 'warn',
        'is_skipped': status == 'skipped',
        'started_at': started,
        'ended_at': ended,
        'execution_seconds': dbt_plainsight._node_value(result, 'execution_time'),
        'rows_affected': rows | int if rows is not none else none,
        'failures': dbt_plainsight._node_value(result, 'failures'),
        'message': dbt_plainsight._cut(message, 'text(4000)'),
        'thread_name': dbt_plainsight._node_value(result, 'thread_id')
    }) }}
{% endmacro %}

{#- The SQL expressions of the facts of a result, by column name (without the keys). -#}
{% macro _fact_values(facts) %}
    {{ return({
        'started_at': dbt_plainsight.timestamp_literal(facts.started_at),
        'ended_at': dbt_plainsight.timestamp_literal(facts.ended_at),
        'execution_seconds': dbt_plainsight._lit_seconds(facts.execution_seconds),
        'status': dbt_plainsight._lit_text(facts.status, 'text(20)'),
        'is_success': dbt_plainsight._lit_flag(facts.is_success),
        'is_error': dbt_plainsight._lit_flag(facts.is_error),
        'is_warning': dbt_plainsight._lit_flag(facts.is_warning),
        'is_skipped': dbt_plainsight._lit_flag(facts.is_skipped),
        'rows_affected': dbt_plainsight._lit_number(facts.rows_affected, 'bigint'),
        'failures': dbt_plainsight._lit_number(facts.failures, 'int'),
        'message': dbt_plainsight._lit_text(facts.message, 'text(4000)'),
        'thread_name': dbt_plainsight._lit_text(facts.thread_name, 'text(100)')
    }) }}
{% endmacro %}

{#- The condition that picks the fact row of a node in the current run. -#}
{% macro _fact_condition(node_id) %}
    {{ return(
        'dbt_batch_id = ' ~ dbt_plainsight._lit_text(invocation_id, 'text(36)')
        ~ ' and dbt_node_key = ' ~ dbt_plainsight._log_key(node_id)
    ) }}
{% endmacro %}

{#-
    The logged results: the entries of `results` that have a node of a logged
    resource type and a status other than no-op. Returns a list of
    {'node': node, 'id': unique id, 'facts': facts}.
-#}
{% macro _logged_results(results) %}
    {%- set logged = [] -%}
    {%- set seen = [] -%}
    {%- for result in (results or []) -%}
        {%- set node = dbt_plainsight._node_value(result, 'node') -%}
        {%- set node_id = dbt_plainsight._node_value(node, 'unique_id') -%}
        {%- if node is none or node_id is none or node_id in seen
               or (result.status | string | lower) == 'no-op'
               or dbt_plainsight._node_type(node) not in dbt_plainsight._log_resource_types() -%}
            {%- continue -%}
        {%- endif -%}
        {%- do seen.append(node_id) -%}
        {%- do logged.append({'node': node, 'id': node_id, 'facts': dbt_plainsight._result_facts(result)}) -%}
    {%- endfor -%}
    {{ return(logged) }}
{% endmacro %}

{#-
    Writes the results into fact_dbt_execution. In mode run_end every result is
    inserted. In mode hooks a result without a row is inserted and a row whose
    stored status differs from the final one is updated; the others stay.
-#}
{% macro _log_write_results(logged) %}
    {%- set table_name = 'fact_dbt_execution' -%}
    {%- set stored = {} -%}
    {%- if dbt_plainsight._log_mode() == 'hooks' -%}
        {%- set found = run_query(
            'select n.dbt_node_id, f.status from ' ~ dbt_plainsight._log_table(table_name) ~ ' f join '
            ~ dbt_plainsight._log_table('dim_dbt_node') ~ ' n on n.dbt_node_key = f.dbt_node_key where f.dbt_batch_id = '
            ~ dbt_plainsight._lit_text(invocation_id, 'text(36)')
        ) -%}
        {%- for row in found.rows -%}
            {%- do stored.update({row[0]: row[1] or ''}) -%}
        {%- endfor -%}
    {%- endif -%}

    {%- set new_rows = [] -%}
    {%- set updates = [] -%}
    {%- for item in logged -%}
        {%- set values = dbt_plainsight._fact_values(item.facts) -%}
        {%- if item.id not in stored -%}
            {%- set row = {} -%}
            {%- do row.update(values) -%}
            {%- do row.update({
                'dbt_batch_key': dbt_plainsight._log_batch_key(),
                'dbt_node_key': dbt_plainsight._log_key(item.id),
                'dbt_batch_id': dbt_plainsight._lit_text(invocation_id, 'text(36)')
            }) -%}
            {%- do new_rows.append(row) -%}
        {%- elif stored[item.id] != item.facts.status -%}
            {%- set assignments = [] -%}
            {%- for name, expression in values.items() -%}
                {%- do assignments.append([name, expression]) -%}
            {%- endfor -%}
            {%- do updates.append(dbt_plainsight._log_update(table_name, assignments, dbt_plainsight._fact_condition(item.id))) -%}
        {%- endif -%}
    {%- endfor -%}
    {%- do dbt_plainsight._log_run(dbt_plainsight._log_insert(table_name, new_rows)) -%}
    {%- do dbt_plainsight._log_run(updates) -%}
{% endmacro %}

{#- Counts of the logged results, as the dict that _log_batch_row reads as `final`. -#}
{% macro _log_final(logged) %}
    {%- set now = dbt_plainsight.utc_now() -%}
    {%- set counts = {'error': 0, 'warning': 0, 'skipped': 0} -%}
    {%- for item in logged -%}
        {%- if item.facts.is_error -%}{%- do counts.update({'error': counts.error + 1}) -%}{%- endif -%}
        {%- if item.facts.is_warning -%}{%- do counts.update({'warning': counts.warning + 1}) -%}{%- endif -%}
        {%- if item.facts.is_skipped -%}{%- do counts.update({'skipped': counts.skipped + 1}) -%}{%- endif -%}
    {%- endfor -%}
    {{ return({
        'ended_at': now,
        'seconds': (now - run_started_at).total_seconds(),
        'status': 'error' if counts.error > 0 else 'success',
        'node_count': logged | length,
        'error_count': counts.error,
        'warning_count': counts.warning,
        'skipped_count': counts.skipped
    }) }}
{% endmacro %}

{#- Facts of a node that is running: what is given, the flags no, everything else missing. -#}
{% macro _empty_facts(given) %}
    {%- set facts = {
        'status': none, 'is_success': false, 'is_error': false, 'is_warning': false, 'is_skipped': false,
        'started_at': none, 'ended_at': none, 'execution_seconds': none, 'rows_affected': none,
        'failures': none, 'message': none, 'thread_name': none
    } -%}
    {%- do facts.update(given) -%}
    {{ return(facts) }}
{% endmacro %}
