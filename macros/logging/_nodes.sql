{#-
    dim_dbt_node: reading the attributes of a dbt node and synchronising the
    table with a list of nodes.
-#}

{#- The names of the attribute columns of dim_dbt_node. -#}
{% macro _node_attribute_names() %}
    {{ return(['node_name', 'resource_type', 'materialization', 'package_name', 'database_name',
               'schema_name', 'relation_name', 'file_path', 'tags']) }}
{% endmacro %}

{#-
    Compares nodes with the rows of dim_dbt_node that exist and returns the
    statements that bring the table up to date: {'rows': rows to insert (dicts
    of SQL expressions), 'updates': update statements}. Pure Jinja, no
    database access, and no macro call per value: this is a hot path.

    existing: dbt_node_id -> dict of attribute name -> stored text ('' when missing).
    A node's attributes are read straight from the node (a dict in the graph,
    an object in the results); a missing attribute is none, never Undefined.
-#}
{% macro _log_node_rows(nodes, existing, ctx, now) %}
    {%- set table_name = 'dim_dbt_node' -%}
    {%- set names = dbt_plainsight._node_attribute_names() -%}
    {%- set types = {'model': 1, 'seed': 1, 'snapshot': 1, 'test': 1, 'unit_test': 1} -%}
    {%- set columns = ctx.columns -%}
    {%- set new_rows = [] -%}
    {%- set updates = [] -%}
    {%- set seen = {} -%}
    {%- for node in nodes -%}
        {%- set node_id = node.unique_id if node.unique_id is defined else none -%}
        {%- set resource_type = (node.resource_type | string) if node.resource_type is defined and node.resource_type is not none else none -%}
        {%- if node_id is none or node_id in seen or resource_type not in types -%}
            {%- continue -%}
        {%- endif -%}
        {%- do seen.update({node_id: 1}) -%}

        {%- set name = node.name if node.name is defined else none -%}
        {%- set alias = node.alias if node.alias is defined else none -%}
        {%- set config = node.config if node.config is defined else none -%}
        {%- set tags = node.tags if node.tags is defined and node.tags else none -%}
        {%- set raw = {
            'node_name': name,
            'resource_type': resource_type,
            'materialization': config.materialized if config is not none and config.materialized is defined else none,
            'package_name': node.package_name if node.package_name is defined else none,
            'database_name': node.database if node.database is defined else none,
            'schema_name': node.schema if node.schema is defined else none,
            'relation_name': alias if alias else name,
            'file_path': node.original_file_path if node.original_file_path is defined else none,
            'tags': (tags | map('string') | sort | join(',')) if tags is not none else none
        } -%}

        {#- cut to the column size, so that a long value never looks changed -#}
        {%- for attribute in names -%}
            {%- set value = raw[attribute] -%}
            {%- if value is not none -%}
                {%- set value = value | string -%}
                {%- set size = columns[attribute].size -%}
                {%- if size is not none -%}{%- set value = value[:size] -%}{%- endif -%}
                {%- do raw.update({attribute: value}) -%}
            {%- endif -%}
        {%- endfor -%}

        {%- set changed = [] -%}
        {%- if node_id in existing -%}
            {%- set stored = existing[node_id] -%}
            {%- for attribute in names -%}
                {%- if (raw[attribute] or '') != stored[attribute] -%}{%- do changed.append(attribute) -%}{%- endif -%}
            {%- endfor -%}
        {%- endif -%}

        {%- if node_id not in existing or changed | length > 0 -%}
            {%- do raw.update({'dbt_node_id': node_id}) -%}
            {%- set literals = dbt_plainsight._log_row_literals(ctx, raw) -%}
            {%- if node_id not in existing -%}
                {%- do literals.update({
                    'dbt_node_key': ctx.key | replace('__ps_value__', literals['dbt_node_id']),
                    'first_seen_at': now,
                    'updated_at': now
                }) -%}
                {%- do new_rows.append(literals) -%}
            {%- else -%}
                {%- set assignments = [] -%}
                {%- for attribute in names -%}
                    {%- do assignments.append([attribute, literals[attribute]]) -%}
                {%- endfor -%}
                {%- do assignments.append(['updated_at', now]) -%}
                {%- do updates.append(dbt_plainsight._log_update(table_name, assignments, 'dbt_node_id = ' ~ literals['dbt_node_id'])) -%}
            {%- endif -%}
        {%- endif -%}
    {%- endfor -%}
    {{ return({'rows': new_rows, 'updates': updates}) }}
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
    {%- set ctx = dbt_plainsight._log_context(table_name) -%}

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

    {%- set work = dbt_plainsight._log_node_rows(nodes, existing, ctx, now) -%}
    {%- do dbt_plainsight._log_run(dbt_plainsight._log_insert(table_name, work.rows, 'dbt_node_id')) -%}
    {%- do dbt_plainsight._log_run(work.updates) -%}
    {{ return(work.rows | length + work.updates | length) }}
{% endmacro %}
