{#-
    dim_dbt_node: reading the attributes of a dbt node and synchronising the
    table with a list of nodes.
-#}

{#- The resource types that are logged. -#}
{% macro _log_resource_types() %}
    {{ return(['model', 'seed', 'snapshot', 'test', 'unit_test']) }}
{% endmacro %}

{#- A key of a node (a dict in the graph, an object in the results), or none when it has none. -#}
{% macro _node_value(item, name) %}
    {%- if item is none -%}
        {{ return(none) }}
    {%- endif -%}
    {%- set value = item[name] -%}
    {%- if value is not defined or value is none -%}
        {{ return(none) }}
    {%- endif -%}
    {{ return(value) }}
{% endmacro %}

{#- The resource type of a node as plain text, or none. -#}
{% macro _node_type(node) %}
    {%- set value = dbt_plainsight._node_value(node, 'resource_type') -%}
    {{ return(none if value is none else (value | string)) }}
{% endmacro %}

{#-
    The attributes of a node as a dict of plain texts or none, already cut to
    the size of their column. A missing attribute is none, never Undefined.
-#}
{% macro _node_attributes(node) %}
    {%- set table_name = 'dim_dbt_node' -%}
    {%- set config = dbt_plainsight._node_value(node, 'config') -%}
    {%- set name = dbt_plainsight._node_value(node, 'name') -%}
    {%- set alias = dbt_plainsight._node_value(node, 'alias') -%}
    {%- set materialized = dbt_plainsight._node_value(config, 'materialized') -%}
    {%- set tags = dbt_plainsight._node_value(node, 'tags') -%}
    {%- set tag_text = (tags | map('string') | sort | join(',')) if tags else none -%}
    {%- set values = {
        'node_name': name,
        'resource_type': dbt_plainsight._node_type(node),
        'materialization': materialized,
        'package_name': dbt_plainsight._node_value(node, 'package_name'),
        'database_name': dbt_plainsight._node_value(node, 'database'),
        'schema_name': dbt_plainsight._node_value(node, 'schema'),
        'relation_name': alias if alias else name,
        'file_path': dbt_plainsight._node_value(node, 'original_file_path'),
        'tags': tag_text
    } -%}
    {%- set result = {} -%}
    {%- for key, value in values.items() -%}
        {%- do result.update({key: dbt_plainsight._cut(value, dbt_plainsight._log_kind(table_name, key))}) -%}
    {%- endfor -%}
    {{ return(result) }}
{% endmacro %}

{#- The ten names of the attribute columns. -#}
{% macro _node_attribute_names() %}
    {{ return(['node_name', 'resource_type', 'materialization', 'package_name', 'database_name',
               'schema_name', 'relation_name', 'file_path', 'tags']) }}
{% endmacro %}

{#-
    Makes dim_dbt_node agree with a list of dbt nodes: new nodes are inserted,
    nodes with a changed attribute are updated, the rest is not written.
    Returns the number of nodes written.
-#}
{% macro _log_sync_nodes(nodes) %}
    {%- set table_name = 'dim_dbt_node' -%}
    {%- set names = dbt_plainsight._node_attribute_names() -%}
    {%- set now = dbt_plainsight.timestamp_literal(dbt_plainsight.utc_now()) -%}

    {#- the rows that exist: dbt_node_id and the attributes, in the order of `names` -#}
    {%- set existing = {} -%}
    {%- set found = run_query(
        'select dbt_node_id, ' ~ (names | join(', ')) ~ ' from ' ~ dbt_plainsight._log_table(table_name)
    ) -%}
    {%- for row in found.rows -%}
        {%- set stored = {} -%}
        {%- for name in names -%}
            {%- do stored.update({name: (row[loop.index] or '') | string}) -%}
        {%- endfor -%}
        {%- do existing.update({row[0]: stored}) -%}
    {%- endfor -%}

    {%- set new_rows = [] -%}
    {%- set updates = [] -%}
    {%- set seen = [] -%}
    {%- for node in nodes -%}
        {%- set node_id = dbt_plainsight._node_value(node, 'unique_id') -%}
        {%- if node_id is none or node_id in seen or dbt_plainsight._node_type(node) not in dbt_plainsight._log_resource_types() -%}
            {%- continue -%}
        {%- endif -%}
        {%- do seen.append(node_id) -%}
        {%- set attributes = dbt_plainsight._node_attributes(node) -%}

        {%- if node_id not in existing -%}
            {%- set row = {
                'dbt_node_key': dbt_plainsight._log_key(node_id),
                'dbt_node_id': dbt_plainsight._lit_text(node_id, 'text(500)'),
                'first_seen_at': now,
                'updated_at': now
            } -%}
            {%- for name in names -%}
                {%- do row.update({name: dbt_plainsight._lit_text(attributes[name], dbt_plainsight._log_kind(table_name, name))}) -%}
            {%- endfor -%}
            {%- do new_rows.append(row) -%}
        {%- else -%}
            {%- set changed = [] -%}
            {%- for name in names -%}
                {%- if (attributes[name] or '') != existing[node_id][name] -%}
                    {%- do changed.append(name) -%}
                {%- endif -%}
            {%- endfor -%}
            {%- if changed | length > 0 -%}
                {%- set assignments = [] -%}
                {%- for name in names -%}
                    {%- do assignments.append([name, dbt_plainsight._lit_text(attributes[name], dbt_plainsight._log_kind(table_name, name))]) -%}
                {%- endfor -%}
                {%- do assignments.append(['updated_at', now]) -%}
                {%- do updates.append(dbt_plainsight._log_update(
                    table_name, assignments,
                    'dbt_node_id = ' ~ dbt_plainsight._lit_text(node_id, 'text(500)')
                )) -%}
            {%- endif -%}
        {%- endif -%}
    {%- endfor -%}

    {%- do dbt_plainsight._log_run(dbt_plainsight._log_insert(table_name, new_rows, 'dbt_node_id')) -%}
    {%- do dbt_plainsight._log_run(updates) -%}
    {{ return(new_rows | length + updates | length) }}
{% endmacro %}
