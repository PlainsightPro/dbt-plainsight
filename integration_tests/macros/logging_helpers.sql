{#-
    Helpers of the area logging. A check test returns one row per problem
    (columns problem and detail); a test with no rows passes.
-#}

{#- A log table, written the way the package writes it. -#}
{% macro logging__t(table_name) %}
    {{ return(dbt_plainsight._log_table(table_name)) }}
{% endmacro %}

{#- Removes the schemas of the scenarios, so that a script can run twice. Use with run-operation. -#}
{% macro logging__reset(schemas) %}
    {%- for schema_name in schemas -%}
        {%- do adapter.drop_schema(api.Relation.create(database=target.database, schema=schema_name)) -%}
    {%- endfor -%}
{% endmacro %}

{#- One problem row: a fixed text and an optional detail expression. -#}
{% macro logging__problem(text, detail='null') %}
    {{ return('select ' ~ dbt_plainsight.cast_as(dbt_plainsight.string_literal(text), 'text(200)') ~ ' as problem, '
        ~ dbt_plainsight.cast_as(detail, 'text(200)') ~ ' as detail') }}
{% endmacro %}

{#- The body of a check: problems is a list of [text, detail, 'from ... where ...']. -#}
{% macro logging__check(problems) %}
    {%- set queries = [] -%}
    {%- for item in problems -%}
        {%- do queries.append(logging__problem(item[0], item[1]) ~ " " ~ item[2]) -%}
    {%- endfor -%}
    {{ return(queries | join(' union all ')) }}
{% endmacro %}

{#- A condition: the expression differs from the expected value (missing counted as equal to missing). -#}
{% macro logging__differs(expression, expected) %}
    {{ return(dbt_plainsight.is_distinct(expression, expected)) }}
{% endmacro %}

{% macro logging__int(value) %}
    {{ return(dbt_plainsight.cast_as(value | string, 'int')) }}
{% endmacro %}

{#-
    The nodes of the fixture and what a log must say about each, as a select:
    node_name, resource_type, materialization, status, is_success, is_error,
    is_warning, is_skipped, has_moments (1 when the node ran).
-#}
{% macro logging__expected() %}
    {%- set rows = [
        ['logging__fx_table',       'model', 'table',       'success', 1, 0, 0, 0, 1],
        ['logging__fx_view',        'model', 'view',        'success', 1, 0, 0, 0, 1],
        ['logging__fx_incremental', 'model', 'incremental', 'success', 1, 0, 0, 0, 1],
        ['logging__fx_seed',        'seed',  'seed',        'success', 1, 0, 0, 0, 1],
        ['logging__fx_broken',      'model', 'table',       'error',   0, 1, 0, 0, 1],
        ['logging__fx_downstream',  'model', 'table',       'skipped', 0, 0, 0, 1, 0],
        ['logging__fx_test_pass',   'test',  'test',        'pass',    1, 0, 0, 0, 1],
        ['logging__fx_test_fail',   'test',  'test',        'fail',    0, 1, 0, 0, 1],
        ['logging__fx_test_warn',   'test',  'test',        'warn',    0, 0, 1, 0, 1]
    ] -%}
    {%- set selects = [] -%}
    {%- for r in rows -%}
        {%- do selects.append(
            'select ' ~ dbt_plainsight.cast_as("'" ~ r[0] ~ "'", 'text(100)') ~ ' as node_name, '
            ~ dbt_plainsight.cast_as("'" ~ r[1] ~ "'", 'text(100)') ~ ' as resource_type, '
            ~ dbt_plainsight.cast_as("'" ~ r[2] ~ "'", 'text(100)') ~ ' as materialization, '
            ~ dbt_plainsight.cast_as("'" ~ r[3] ~ "'", 'text(100)') ~ ' as status, '
            ~ logging__int(r[4]) ~ ' as is_success, ' ~ logging__int(r[5]) ~ ' as is_error, '
            ~ logging__int(r[6]) ~ ' as is_warning, ' ~ logging__int(r[7]) ~ ' as is_skipped, '
            ~ logging__int(r[8]) ~ ' as has_moments'
        ) -%}
    {%- endfor -%}
    {{ return(selects | join(' union all ')) }}
{% endmacro %}

{#- The checks on dim_dbt_batch of a schema with `batches` runs, all built and failing the same way. -#}
{% macro logging__check_batch(mode, batches) %}
    {%- set b = logging__t('dim_dbt_batch') -%}
    {%- set key = dbt_plainsight.surrogate_key_bigint(['x.dbt_batch_id']) -%}
    {%- set d = logging__differs -%}
    {%- set text = dbt_plainsight._lit_text -%}
    {%- set columns = [
        ['status', text('error', 'text(100)')], ['dbt_command', text('build', 'text(100)')],
        ['log_mode', text(mode, 'text(100)')], ['project_name', text(project_name, 'text(100)')],
        ['environment', text(target.name, 'text(100)')], ['target_name', text(target.name, 'text(100)')],
        ['package_version', text(dbt_plainsight._package_version(), 'text(100)')],
        ['adapter_type', text(target.type, 'text(100)')], ['external_run_id', text(none, 'text(100)')],
        ['node_count', logging__int(9)], ['error_count', logging__int(2)],
        ['warning_count', logging__int(1)], ['skipped_count', logging__int(1)]
    ] -%}
    {%- set problems = [
        ['batch rows', 'null', 'from (select count(*) as n from ' ~ b ~ ') x where x.n <> ' ~ batches],
        ['batch key', 'x.dbt_batch_id', 'from ' ~ b ~ ' x where ' ~ d('x.dbt_batch_key', key)],
        ['full refresh', 'null', 'from ' ~ b ~ ' x where ' ~ d('cast(x.is_full_refresh as ' ~ dbt_plainsight.type_sql('int') ~ ')', '0')],
        ['selection', 'null', 'from ' ~ b ~ ' x where x.selection is null'],
        ['threads', 'null', 'from ' ~ b ~ ' x where x.threads is null or x.threads < 1'],
        ['moments', 'x.dbt_batch_id', 'from ' ~ b ~ ' x where x.started_at is null or x.ended_at is null or x.started_at > x.ended_at'],
        ['seconds', 'x.dbt_batch_id', 'from ' ~ b ~ ' x where x.execution_seconds is null or x.execution_seconds < 0']
    ] -%}
    {%- for column in columns -%}
        {%- do problems.append([column[0], 'x.dbt_batch_id', 'from ' ~ b ~ ' x where ' ~ d('x.' ~ column[0], column[1])]) -%}
    {%- endfor -%}
    {{ return(logging__check(problems)) }}
{% endmacro %}

{#- The checks on dim_dbt_node and fact_dbt_execution of a schema with `batches` runs of the fixture. -#}
{% macro logging__check_nodes(batches) %}
    {%- set b = logging__t('dim_dbt_batch') -%}
    {%- set n = logging__t('dim_dbt_node') -%}
    {%- set f = logging__t('fact_dbt_execution') -%}
    {%- set e = '(' ~ logging__expected() ~ ')' -%}
    {%- set int_type = dbt_plainsight.type_sql('int') -%}
    {%- set node_key = dbt_plainsight.surrogate_key_bigint(['x.dbt_node_id']) -%}
    {%- set batch_key = dbt_plainsight.surrogate_key_bigint(['x.dbt_batch_id']) -%}
    {%- set fact_match =
        'select 1 from ' ~ f ~ ' f join ' ~ n ~ ' n on n.dbt_node_key = f.dbt_node_key'
        ~ ' where f.dbt_batch_id = b.dbt_batch_id and f.dbt_batch_key = b.dbt_batch_key and n.node_name = e.node_name'
        ~ ' and f.status = e.status'
        ~ ' and cast(f.is_success as ' ~ int_type ~ ') = e.is_success and cast(f.is_error as ' ~ int_type ~ ') = e.is_error'
        ~ ' and cast(f.is_warning as ' ~ int_type ~ ') = e.is_warning and cast(f.is_skipped as ' ~ int_type ~ ') = e.is_skipped'
        ~ ' and (case when f.started_at is null then 0 else 1 end) = e.has_moments'
        ~ ' and (case when f.ended_at is null then 0 else 1 end) = e.has_moments'
    -%}
    {%- set problems = [
        ['node rows', 'null', 'from (select count(*) as c from ' ~ n ~ ') x where x.c <> 9'],
        ['node missing or wrong', 'e.node_name',
            'from ' ~ e ~ ' e where not exists (select 1 from ' ~ n ~ ' x where x.node_name = e.node_name'
            ~ ' and x.resource_type = e.resource_type and x.materialization = e.materialization)'],
        ['node key', 'x.dbt_node_id', 'from ' ~ n ~ ' x where x.dbt_node_key <> ' ~ node_key],
        ['node details', 'x.dbt_node_id', 'from ' ~ n ~ ' x where x.file_path is null or x.package_name is null or x.schema_name is null'
            ~ ' or x.relation_name is null or x.first_seen_at is null or x.updated_at is null'],
        ['exposure logged', 'x.node_name', 'from ' ~ n ~ " x where x.resource_type = 'exposure' or x.node_name like '%exposure%'"],
        ['fact rows', 'null', 'from (select count(*) as c from ' ~ f ~ ') x where x.c <> ' ~ (9 * batches)],
        ['fact missing or wrong', 'e.node_name', 'from ' ~ b ~ ' b cross join ' ~ e ~ ' e where not exists (' ~ fact_match ~ ')'],
        ['fact batch key', 'x.dbt_batch_id', 'from ' ~ f ~ ' x where x.dbt_batch_key <> ' ~ batch_key],
        ['fact without node', 'null', 'from ' ~ f ~ ' x where not exists (select 1 from ' ~ n ~ ' n where n.dbt_node_key = x.dbt_node_key)'],
        ['fact still running', 'x.dbt_batch_id', 'from ' ~ f ~ " x where x.status = 'running'"],
        ['seconds of a success', 'x.dbt_batch_id',
            'from ' ~ f ~ ' x where cast(x.is_success as ' ~ int_type ~ ') = 1 and (x.execution_seconds is null or x.execution_seconds < 0)'],
        ['message of the failing model', 'null',
            'from ' ~ f ~ ' x join ' ~ n ~ " n on n.dbt_node_key = x.dbt_node_key where n.node_name = 'logging__fx_broken'"
            ~ ' and (x.message is null or x.message = ' ~ dbt_plainsight.cast_as("''", 'text(10)') ~ ')'],
        ['moments of a skipped node', 'null',
            'from ' ~ f ~ ' x where cast(x.is_skipped as ' ~ int_type ~ ') = 1 and (x.started_at is not null or x.ended_at is not null)']
    ] -%}
    {{ return(logging__check(problems)) }}
{% endmacro %}

{#-
    Benchmark of the hot paths of the package, with synthetic values (not
    called by the ci script):
        dbt run-operation logging__benchmark --args '{n: 2000}'
    Logs the seconds to build n node rows (compared with an empty table), n
    fact rows and n keys.
-#}
{% macro logging__benchmark(n=2000) %}
    {%- set now = dbt_plainsight.utc_now() -%}
    {%- set nodes = [] -%}
    {%- set logged = [] -%}
    {%- for i in range(n) -%}
        {%- set node_id = 'model.p.node_' ~ i -%}
        {%- do nodes.append({'unique_id': node_id, 'name': 'node_' ~ i, 'resource_type': 'model',
            'config': {'materialized': 'table'}, 'package_name': 'p', 'database': 'db', 'schema': 'sch',
            'alias': 'node_' ~ i, 'original_file_path': 'models/x/node_' ~ i ~ '.sql', 'tags': ['b', 'a']}) -%}
        {%- do logged.append({'id': node_id, 'facts': {'status': 'success', 'is_success': true, 'is_error': false,
            'is_warning': false, 'is_skipped': false, 'started_at': now, 'ended_at': now, 'execution_seconds': 1.5,
            'rows_affected': 10, 'failures': none, 'message': 'OK 10', 'thread_name': 'Thread-1'}}) -%}
    {%- endfor -%}

    {%- set started = modules.datetime.datetime.now() -%}
    {%- set node_work = dbt_plainsight._log_node_rows(nodes, {}, dbt_plainsight._log_context('dim_dbt_node'),
        dbt_plainsight.timestamp_literal(now)) -%}
    {%- set after_nodes = modules.datetime.datetime.now() -%}
    {%- set fact_work = dbt_plainsight._log_fact_rows(logged, {}, dbt_plainsight._log_context('fact_dbt_execution'),
        dbt_plainsight._log_batch_key()) -%}
    {%- set after_facts = modules.datetime.datetime.now() -%}
    {%- set ctx = dbt_plainsight._log_context('dim_dbt_node') -%}
    {%- for i in range(n) -%}
        {%- set key = ctx.key | replace('__ps_value__', "'model.p.node_" ~ i ~ "'") -%}
    {%- endfor -%}
    {%- set after_keys = modules.datetime.datetime.now() -%}
    {{ log('benchmark n=' ~ n ~ ': nodes ' ~ (after_nodes - started).total_seconds() ~ ' s (' ~ (node_work.rows | length)
        ~ ' rows), facts ' ~ (after_facts - after_nodes).total_seconds() ~ ' s (' ~ (fact_work.rows | length)
        ~ ' rows), keys ' ~ (after_keys - after_facts).total_seconds() ~ ' s', info=True) }}
{% endmacro %}
