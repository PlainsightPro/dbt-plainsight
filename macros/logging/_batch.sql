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
    The facts of one result: plain values, not yet SQL, named like the columns
    of fact_dbt_execution. Moments come from the timing entry named execute,
    else compile. Attributes are read inline; a missing one is none.
-#}
{% macro _result_facts(result) %}
    {%- set status = (result.status | string | lower) -%}
    {%- set timing = result.timing if result.timing is defined and result.timing else [] -%}
    {%- set picked = {} -%}
    {%- for wanted in ['execute', 'compile'] -%}
        {%- for entry in timing -%}
            {%- if 'entry' not in picked and entry.name == wanted and entry.started_at is defined and entry.started_at is not none -%}
                {%- do picked.update({'entry': entry}) -%}
            {%- endif -%}
        {%- endfor -%}
    {%- endfor -%}
    {%- set entry = picked.get('entry') -%}

    {%- set response = result.adapter_response if result.adapter_response is defined else none -%}
    {%- set rows = response.rows_affected if response is not none and response.rows_affected is defined else none -%}
    {%- if rows is not number or rows < 0 -%}
        {%- set rows = none -%}
    {%- endif -%}
    {%- set message = result.message if result.message is defined else none -%}
    {%- if message is not none -%}
        {%- set message = (message | string)[:4000] -%}
    {%- endif -%}

    {{ return({
        'status': status,
        'is_success': status in ['success', 'pass'],
        'is_error': status in ['error', 'fail', 'runtime error'],
        'is_warning': status == 'warn',
        'is_skipped': status == 'skipped',
        'started_at': entry.started_at if entry is not none else none,
        'ended_at': entry.completed_at if entry is not none and entry.completed_at is defined else none,
        'execution_seconds': result.execution_time if result.execution_time is defined else none,
        'rows_affected': (rows | int) if rows is not none else none,
        'failures': result.failures if result.failures is defined else none,
        'message': message,
        'thread_name': result.thread_id if result.thread_id is defined else none
    }) }}
{% endmacro %}

{#-
    The key of a node, as an SQL expression. Everywhere the same rule: the
    standard key of the node's unique id cut to the size of dbt_node_id, so
    that the dimension, the fact and the hooks always agree.
-#}
{% macro _log_node_key(node_id) %}
    {{ return(dbt_plainsight._log_key((node_id | string)[:500])) }}
{% endmacro %}

{#- The condition that picks the fact row of a node in the current run. -#}
{% macro _fact_condition(node_id) %}
    {{ return(
        'dbt_batch_id = ' ~ dbt_plainsight._lit_text(invocation_id, 'text(36)')
        ~ ' and dbt_node_key = ' ~ dbt_plainsight._log_node_key(node_id)
    ) }}
{% endmacro %}

{#-
    The logged results: the entries of `results` that have a node of a logged
    resource type and a status other than no-op. Returns a list of
    {'node': node, 'id': unique id, 'facts': facts}.
-#}
{% macro _logged_results(results) %}
    {%- set logged = [] -%}
    {%- set seen = {} -%}
    {%- set types = {'model': 1, 'seed': 1, 'snapshot': 1, 'test': 1, 'unit_test': 1} -%}
    {%- for result in (results or []) -%}
        {%- set node = result.node if result.node is defined else none -%}
        {%- set node_id = node.unique_id if node is not none and node.unique_id is defined else none -%}
        {%- if node_id is none or node_id in seen or (result.status | string | lower) == 'no-op'
               or (node.resource_type | string) not in types -%}
            {%- continue -%}
        {%- endif -%}
        {%- do seen.update({node_id: 1}) -%}
        {%- do logged.append({'node': node, 'id': node_id, 'facts': dbt_plainsight._result_facts(result)}) -%}
    {%- endfor -%}
    {{ return(logged) }}
{% endmacro %}

{#-
    The statements that write the logged results. stored: unique id -> status
    already stored for this run ({} in mode run_end). A result without a row
    becomes an insert row, a row whose status differs becomes an update, the
    others are left alone. Returns {'rows': [...], 'updates': [...]}. Pure
    Jinja and no macro call per value: this is a hot path.
-#}
{% macro _log_fact_rows(logged, stored, ctx, batch_key) %}
    {%- set table_name = 'fact_dbt_execution' -%}
    {%- set names = ['started_at', 'ended_at', 'execution_seconds', 'status', 'is_success', 'is_error', 'is_warning',
                     'is_skipped', 'rows_affected', 'failures', 'message', 'thread_name'] -%}
    {%- set new_rows = [] -%}
    {%- set updates = [] -%}
    {%- for item in logged -%}
        {%- if item.id not in stored -%}
            {%- set raw = {'dbt_batch_id': invocation_id} -%}
            {%- do raw.update(item.facts) -%}
            {%- set literals = dbt_plainsight._log_row_literals(ctx, raw) -%}
            {%- do literals.update({
                'dbt_batch_key': batch_key,
                'dbt_node_key': ctx.key | replace('__ps_value__', "'" ~ ((item.id | string)[:500] | replace('\\', ctx.backslash) | replace("'", ctx.quote)) ~ "'")
            }) -%}
            {%- do new_rows.append(literals) -%}
        {%- elif stored[item.id] != item.facts.status -%}
            {%- set literals = dbt_plainsight._log_row_literals(ctx, item.facts) -%}
            {%- set assignments = [] -%}
            {%- for name in names -%}
                {%- do assignments.append([name, literals[name]]) -%}
            {%- endfor -%}
            {%- do updates.append(dbt_plainsight._log_update(table_name, assignments, dbt_plainsight._fact_condition(item.id))) -%}
        {%- endif -%}
    {%- endfor -%}
    {{ return({'rows': new_rows, 'updates': updates}) }}
{% endmacro %}

{#-
    Writes the results into fact_dbt_execution. In mode run_end every result is
    inserted. In mode hooks the rows this run already has are read first.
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
    {%- set work = dbt_plainsight._log_fact_rows(logged, stored, dbt_plainsight._log_context(table_name), dbt_plainsight._log_batch_key()) -%}
    {%- do dbt_plainsight._log_run(dbt_plainsight._log_insert(table_name, work.rows)) -%}
    {%- do dbt_plainsight._log_run(work.updates) -%}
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
