{#-
    A fact of the star schema: the measurements of one business process, one
    row per event, with the keys of the dimensions it is reported by.

        {{ dbt_plainsight.fact(
            source = ref('ads_sales_order_line'),
            key    = {'sales_key': 'sales_order_line_pk'},
            dimensions = [
                {'key': 'customer_key', 'dimension': 'dim_customer',
                 'on': {'customer_id': 'customer_id'}},
                {'key': 'ship_to_customer_key', 'dimension': 'dim_customer',
                 'on': {'ship_to_customer_id': 'customer_id'}},
                {'key': 'supplier_key', 'dimension': 'dim_supplier',
                 'on': ['supplier_code'],
                 'not_applicable_when': "ledger_type <> 'AP'",
                 'unknown_when': "supplier_code = '?'"}
            ],
            dates   = {'order_date_key': 'order_date'},
            columns = {
                'order_number': 'text(20)',
                'quantity':     'int',
                'net_amount':   {'type': 'decimal(19,4)', 'expr': 'quantity * unit_price - discount_amount'}
            }
        ) }}

    Arguments
        source      a relation (ref, source), or a subquery in parentheses with an alias;
                    it is written directly after `from`
        columns     dict in output order; see docs/design.md, "Column specifications"
        dimensions  list of lookups, see below
        dates       {'<date key column>': '<source date column or expression>'}
        key         optional {'<key column>': '<source column or expression>'}; cast to bigint
        where       a condition on the source: which rows are in

    A lookup is a dict:
        key                  name of the key column in the fact (required)
        dimension            a model name (the macro calls ref) or a relation (required)
        on                   {'<source column or expression>': '<dimension column>'},
                             or a list of names when they are equal on both sides (required)
        dimension_key        key column of the dimension; default: the dimension's name
                             without dim_, plus _key
        not_applicable_when  condition that gives -1. Default: every `on` value of the
                             row is missing. false switches the default off.
        unknown_when         condition that gives -2 before a member is looked for
        as_of                a date or moment of the row: take the version of a history
                             dimension that was valid then (a missing value takes the
                             current version)
        valid_from, valid_to validity columns of the history dimension
                             (default valid_from, valid_to)

    Per lookup, in this order: not applicable gives -1; unknown gives -2; a
    member found gives its key; anything else gives -2. The special members of a
    dimension are never matched. A dimension can be looked up more than once
    under different key names.

    All expressions are evaluated against the source before any join, so a
    column name in them is never ambiguous.

    Result columns, in this order: the key, the dimension keys, the date keys,
    the columns, dbt_batch_id.

    The macro sets no materialization; the project does (the standard: table).
-#}
{% macro fact(source, columns, dimensions=none, dates=none, key=none, where=none) %}
    {{ return(dbt_plainsight._fact_sql('fact', source, columns, dimensions, dates, key, where, none)) }}
{% endmacro %}


{#-
    Internal: the fact query, shared by fact() and fact_incremental().
    driving_filter is a condition on the typed driving rows (output column
    names), used by the incremental variant to limit a load.
-#}
{% macro _fact_sql(macro_name, source, columns, dimensions, dates, key, where, driving_filter) %}
    {%- set cols = dbt_plainsight._normalize_columns(columns, macro_name) -%}
    {%- set key_spec = dbt_plainsight._key_spec(key, macro_name) if key is not none else none -%}
    {%- set date_specs = dbt_plainsight._date_specs(dates, macro_name) -%}
    {%- set lookups = [] -%}
    {%- for lookup in (dimensions or []) -%}
        {%- do lookups.append(dbt_plainsight._lookup_spec(lookup, loop.index, macro_name)) -%}
    {%- endfor -%}

    {%- set names = ([key_spec.name] if key_spec else [])
        + (lookups | map(attribute='key') | list)
        + (date_specs | map(attribute='name') | list)
        + (cols | map(attribute='name') | list)
        + ['dbt_batch_id'] -%}
    {%- do dbt_plainsight._check_unique_names(names, macro_name) -%}

    {#- 1. everything that is worked out from the source alone -#}
    {%- set typed_lines = [] -%}
    {%- set final_lines = [] -%}
    {%- if key_spec -%}
        {%- do typed_lines.append(dbt_plainsight.cast_as(key_spec.expression, 'bigint') ~ ' as ' ~ key_spec.name) -%}
        {%- do final_lines.append('d.' ~ key_spec.name) -%}
    {%- endif -%}

    {%- set member_ctes = [] -%}
    {%- set joins = [] -%}
    {%- for lookup in lookups -%}
        {%- set conditions = [] -%}
        {%- for pair in lookup.on -%}
            {%- set helper = lookup.prefix ~ '_on' ~ loop.index -%}
            {%- do typed_lines.append(pair.source ~ ' as ' ~ helper) -%}
            {%- do conditions.append(lookup.alias ~ '.on' ~ loop.index ~ ' = d.' ~ helper) -%}
        {%- endfor -%}

        {%- set not_applicable_when = none -%}
        {%- if lookup.not_applicable_when is not none -%}
            {%- do typed_lines.append(
                'case when ' ~ lookup.not_applicable_when ~ ' then 1 else 0 end as ' ~ lookup.prefix ~ '_na'
            ) -%}
            {%- set not_applicable_when = 'd.' ~ lookup.prefix ~ '_na = 1' -%}
        {%- endif -%}

        {%- set unknown_when = none -%}
        {%- if lookup.unknown_when is not none -%}
            {%- do typed_lines.append(
                'case when ' ~ lookup.unknown_when ~ ' then 1 else 0 end as ' ~ lookup.prefix ~ '_unknown'
            ) -%}
            {%- set unknown_when = 'd.' ~ lookup.prefix ~ '_unknown = 1' -%}
        {%- endif -%}

        {%- set member_lines = [lookup.dimension_key ~ ' as member_key'] -%}
        {%- for pair in lookup.on -%}
            {%- do member_lines.append(pair.dimension ~ ' as on' ~ loop.index) -%}
        {%- endfor -%}

        {%- if lookup.as_of is not none -%}
            {%- set as_of = 'd.' ~ lookup.prefix ~ '_as_of' -%}
            {%- do typed_lines.append(dbt_plainsight.cast_as(lookup.as_of, 'datetime') ~ ' as ' ~ lookup.prefix ~ '_as_of') -%}
            {%- do member_lines.append(lookup.valid_from ~ ' as valid_from') -%}
            {%- do member_lines.append(lookup.valid_to ~ ' as valid_to') -%}
            {#- the version valid at that moment (from inclusive, to exclusive);
                without a moment, the current version -#}
            {%- do conditions.append(
                '((' ~ as_of ~ ' is not null and ' ~ lookup.alias ~ '.valid_from <= ' ~ as_of
                ~ ' and (' ~ as_of ~ ' < ' ~ lookup.alias ~ '.valid_to or ' ~ lookup.alias ~ '.valid_to is null))'
                ~ ' or (' ~ as_of ~ ' is null and ' ~ lookup.alias ~ '.valid_to is null))'
            ) -%}
        {%- endif -%}

        {#- the special members are never matched: key >= 0 -#}
        {%- do member_ctes.append(
            lookup.cte ~ ' as (\n\n    select\n        ' ~ member_lines | join(',\n        ')
            ~ '\n    from ' ~ lookup.relation ~ '\n    where ' ~ lookup.dimension_key ~ ' >= 0\n\n)'
        ) -%}
        {%- do joins.append(
            '    left join ' ~ lookup.cte ~ ' ' ~ lookup.alias ~ '\n        on ' ~ conditions | join('\n        and ')
        ) -%}
        {%- do final_lines.append(
            dbt_plainsight.dimension_key(lookup.alias ~ '.member_key', not_applicable_when, unknown_when)
            ~ ' as ' ~ lookup.key
        ) -%}
    {%- endfor -%}

    {%- for date_spec in date_specs -%}
        {%- do typed_lines.append(dbt_plainsight.date_key(date_spec.expression) ~ ' as ' ~ date_spec.name) -%}
        {%- do final_lines.append('d.' ~ date_spec.name) -%}
    {%- endfor -%}

    {%- for col in cols -%}
        {%- do typed_lines.append(dbt_plainsight.cast_as(col.expression, col.kind) ~ ' as ' ~ col.name) -%}
        {%- do final_lines.append('d.' ~ col.name) -%}
    {%- endfor -%}
    {%- do final_lines.append(dbt_plainsight.audit_column()) -%}

    {%- set sql -%}
with source_rows as (

    select *
    from {{ source }}
    {{ dbt_plainsight._where(where) }}

),

typed as (

    select
        {{ typed_lines | join(',\n        ') }}
    from source_rows

),

driving as (

    select *
    from typed
    {{ dbt_plainsight._where(driving_filter) }}

),
{% for member_cte in member_ctes %}
{{ member_cte }},
{% endfor %}
final as (

    select
        {{ final_lines | join(',\n        ') }}
    from driving d
{{ joins | join('\n') }}

)

select * from final
    {%- endset -%}
    {{ return(sql) }}
{% endmacro %}


{#- Internal: the dates argument as a list of {'name', 'expression'}. -#}
{% macro _date_specs(dates, macro_name) %}
    {%- set result = [] -%}
    {%- if dates is none -%}
        {{ return(result) }}
    {%- endif -%}
    {%- if dates is not mapping -%}
        {{ dbt_plainsight._fail(macro_name, "'dates' must be a dict {'<date key column>': '<source date>'}.") }}
    {%- endif -%}
    {%- for name, expression in dates.items() -%}
        {%- do result.append({'name': name, 'expression': expression | string}) -%}
    {%- endfor -%}
    {{ return(result) }}
{% endmacro %}


{#-
    Internal: one lookup, checked and completed.
    Returns key, relation, dimension_key, on (list of {'source', 'dimension'}),
    not_applicable_when, unknown_when, as_of, valid_from, valid_to, and the
    names used inside the query: prefix, alias, cte.
-#}
{% macro _lookup_spec(lookup, index, macro_name) %}
    {%- set allowed = ['key', 'dimension', 'on', 'dimension_key', 'not_applicable_when', 'unknown_when',
                       'as_of', 'valid_from', 'valid_to'] -%}
    {%- if lookup is not mapping -%}
        {{ dbt_plainsight._fail(macro_name, "every entry of 'dimensions' must be a dict; entry " ~ index ~ " is not.") }}
    {%- endif -%}
    {%- for entry in lookup.keys() -%}
        {%- if entry not in allowed -%}
            {{ dbt_plainsight._fail(
                macro_name,
                "lookup " ~ index ~ " has the unknown entry '" ~ entry ~ "'. Allowed: " ~ allowed | join(', ') ~ "."
            ) }}
        {%- endif -%}
    {%- endfor -%}
    {%- for required in ['key', 'dimension', 'on'] -%}
        {%- if required not in lookup -%}
            {{ dbt_plainsight._fail(macro_name, "lookup " ~ index ~ " needs '" ~ required ~ "'.") }}
        {%- endif -%}
    {%- endfor -%}

    {#- the dimension: a model name or a relation -#}
    {%- set dimension = lookup['dimension'] -%}
    {%- if dimension is string -%}
        {%- set dimension_name = dimension -%}
        {%- set relation = ref(dimension) -%}
    {%- else -%}
        {%- set dimension_name = dimension.identifier -%}
        {%- set relation = dimension -%}
    {%- endif -%}
    {%- set default_key = (dimension_name[4:] if dimension_name[:4] | lower == 'dim_' else dimension_name) ~ '_key' -%}

    {#- the fields a member is matched on -#}
    {%- set on = lookup['on'] -%}
    {%- set pairs = [] -%}
    {%- if on is mapping -%}
        {%- for source_expression, dimension_column in on.items() -%}
            {%- do pairs.append({'source': source_expression | string, 'dimension': dimension_column | string}) -%}
        {%- endfor -%}
    {%- elif on is string -%}
        {%- do pairs.append({'source': on, 'dimension': on}) -%}
    {%- else -%}
        {%- for name in on -%}
            {%- do pairs.append({'source': name | string, 'dimension': name | string}) -%}
        {%- endfor -%}
    {%- endif -%}
    {%- if pairs | length == 0 -%}
        {{ dbt_plainsight._fail(macro_name, "lookup " ~ index ~ " ('" ~ lookup['key'] ~ "') has an empty 'on'.") }}
    {%- endif -%}

    {#- not applicable: an own condition, the default (every `on` value missing), or off -#}
    {%- set given = lookup.get('not_applicable_when') -%}
    {%- if given is sameas false -%}
        {%- set not_applicable_when = none -%}
    {%- elif given is none -%}
        {%- set missing = [] -%}
        {%- for pair in pairs -%}
            {%- do missing.append('(' ~ pair.source ~ ') is null') -%}
        {%- endfor -%}
        {%- set not_applicable_when = missing | join(' and ') -%}
    {%- else -%}
        {%- set not_applicable_when = given | string -%}
    {%- endif -%}

    {{ return({
        'key': lookup['key'],
        'relation': relation,
        'dimension_key': lookup.get('dimension_key') or default_key,
        'on': pairs,
        'not_applicable_when': not_applicable_when,
        'unknown_when': lookup.get('unknown_when'),
        'as_of': lookup.get('as_of'),
        'valid_from': lookup.get('valid_from') or 'valid_from',
        'valid_to': lookup.get('valid_to') or 'valid_to',
        'prefix': 'ps_l' ~ index,
        'alias': 'm' ~ index,
        'cte': 'ps_members_' ~ index
    }) }}
{% endmacro %}
