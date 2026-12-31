{#-
    A dimension that is merged on its key instead of rebuilt (type 1: a changed
    member is overwritten).

    Use it for the one thing a rebuild cannot do: keep a member that has
    disappeared from the source, so that facts which pointed to it keep a real
    member. Optionally such members are flagged, and optionally a load reads
    only the source rows that changed.

        {{ dbt_plainsight.dimension_incremental(
            source       = ref('ads_customer'),
            key          = {'customer_key': 'customer_pk'},
            columns      = {
                'customer_id': 'text(50)',
                'full_name':   'text(200)',
                'updated_at':  'datetime'
            },
            flag_deleted = true,
            watermark    = 'updated_at'
        ) }}

    Arguments
        source        a relation (ref, source), or a subquery in parentheses with an alias
        key           {'<key column>': '<source column or expression>'}; cast to bigint
        columns       dict in output order; see docs/design.md, "Column specifications"
        where         a condition on the source: which members are in
        watermark     a column of the dimension (its name in `columns`). After the first
                      load only source rows with a higher value than the highest one
                      stored are read. A source row with a missing value there is only
                      read by the first load or a full refresh.
        flag_deleted  adds the columns is_deleted and deleted_at. A member whose key is no
                      longer in the key list gets is_deleted yes and the start of the run
                      as deleted_at; a member that returns is reset.
        key_list      a relation that holds every current key, for a source that only holds
                      changed rows. Default: the source itself (after `where`).
        key_list_key  the key column or expression of key_list. Default: the source
                      expression of `key`.

    Result columns: the key, the columns, is_deleted and deleted_at when
    flag_deleted is set, dbt_batch_id (the run that last wrote the row).

    The macro sets materialized='incremental' and unique_key itself. The
    incremental strategy is the adapter's default, or what the project sets.
    A member is never removed; only a full refresh rebuilds the table.
-#}
{% macro dimension_incremental(
    source, key, columns, where=none, watermark=none, flag_deleted=false, key_list=none, key_list_key=none
) %}
    {%- set macro_name = 'dimension_incremental' -%}
    {%- set key_spec = dbt_plainsight._key_spec(key, macro_name) -%}
    {%- set cols = dbt_plainsight._normalize_columns(columns, macro_name) -%}
    {%- set col_names = cols | map(attribute='name') | list -%}
    {%- set flag_names = ['is_deleted', 'deleted_at'] if flag_deleted else [] -%}
    {%- set names = [key_spec.name] + col_names + flag_names + ['dbt_batch_id'] -%}
    {%- do dbt_plainsight._check_unique_names(names, macro_name) -%}

    {%- if watermark is not none and watermark not in col_names -%}
        {{ dbt_plainsight._fail(macro_name, "'watermark' names '" ~ watermark ~ "', which is not one of the columns.") }}
    {%- endif -%}
    {%- if key_list is not none and not flag_deleted -%}
        {{ dbt_plainsight._fail(macro_name, "'key_list' is only used together with flag_deleted=true.") }}
    {%- endif -%}

    {%- do config(materialized='incremental', unique_key=key_spec.name) -%}

    {%- set no = dbt_plainsight.cast_as('0', 'boolean') -%}
    {%- set yes = dbt_plainsight.cast_as('1', 'boolean') -%}
    {%- set no_moment = dbt_plainsight.cast_as('null', 'datetime') -%}

    {%- set typed_lines = [dbt_plainsight.cast_as(key_spec.expression, 'bigint') ~ ' as ' ~ key_spec.name] -%}
    {%- for col in cols -%}
        {%- do typed_lines.append(dbt_plainsight.cast_as(col.expression, col.kind) ~ ' as ' ~ col.name) -%}
    {%- endfor -%}

    {%- set member_lines = [key_spec.name] + col_names -%}
    {%- if flag_deleted -%}
        {%- do member_lines.append(no ~ ' as is_deleted') -%}
        {%- do member_lines.append(no_moment ~ ' as deleted_at') -%}
    {%- endif -%}
    {%- do member_lines.append(dbt_plainsight.audit_column()) -%}

    {#- after the first load: only what changed, plus members that may have returned -#}
    {%- set load_filter = none -%}
    {%- if is_incremental() and watermark is not none -%}
        {%- set highest = '(select max(t.' ~ watermark ~ ') from ' ~ this ~ ' t)' -%}
        {%- set conditions = [watermark ~ ' > ' ~ highest, highest ~ ' is null'] -%}
        {%- if flag_deleted -%}
            {%- do conditions.append(
                key_spec.name ~ ' in (select t.' ~ key_spec.name ~ ' from ' ~ this ~ ' t where t.is_deleted = ' ~ yes ~ ')'
            ) -%}
        {%- endif -%}
        {%- set load_filter = conditions | join('\n       or ') -%}
    {%- endif -%}

    {#- the special members, with the flag columns when asked for -#}
    {%- set special_values = [dbt_plainsight._special_key_values(key_spec.name)] -%}
    {%- for col in cols -%}
        {%- do special_values.append(dbt_plainsight._special_column_values(col)) -%}
    {%- endfor -%}
    {%- if flag_deleted -%}
        {%- do special_values.append(dbt_plainsight._special_fixed_values('is_deleted', no)) -%}
        {%- do special_values.append(dbt_plainsight._special_fixed_values('deleted_at', no_moment)) -%}
    {%- endif -%}
    {%- do special_values.append(dbt_plainsight._special_batch_values()) -%}

    {#- members that are stored but no longer in the key list -#}
    {%- set flag_vanished = flag_deleted and is_incremental() -%}
    {%- set vanished_lines = [] -%}
    {%- if flag_vanished -%}
        {%- do vanished_lines.append('t.' ~ key_spec.name) -%}
        {%- for name in col_names -%}
            {%- do vanished_lines.append('t.' ~ name) -%}
        {%- endfor -%}
        {%- do vanished_lines.append(yes ~ ' as is_deleted') -%}
        {%- do vanished_lines.append(dbt_plainsight.timestamp_literal(run_started_at) ~ ' as deleted_at') -%}
        {%- do vanished_lines.append(dbt_plainsight.audit_column()) -%}
    {%- endif -%}
    {%- set key_list_from = key_list if key_list is not none else 'source_rows' -%}
    {%- set key_list_expression = key_list_key if key_list_key is not none else key_spec.expression -%}

    {%- set column_list = '        ' ~ names | join(',\n        ') -%}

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

known_members as (

    select
        {{ member_lines | join(',\n        ') }}
    from typed
    {{ dbt_plainsight._where(load_filter) }}

),

special_members as (

{{ dbt_plainsight._special_members_sql(special_values) }}

),
{% if flag_vanished %}
current_keys as (

    select {{ dbt_plainsight.cast_as(key_list_expression, 'bigint') }} as current_key
    from {{ key_list_from }}

),

-- stored members that are no longer in the key list: kept, and flagged once
vanished_members as (

    select
        {{ vanished_lines | join(',\n        ') }}
    from {{ this }} t
    where t.{{ key_spec.name }} >= 0
      and t.is_deleted = {{ no }}
      and not exists (
          select 1
          from current_keys k
          where k.current_key = t.{{ key_spec.name }}
      )
      -- a member this load writes anyway is never flagged as well: one row per key
      and not exists (
          select 1
          from known_members m
          where m.{{ key_spec.name }} = t.{{ key_spec.name }}
      )

),
{% endif %}
final as (

    select
{{ column_list }}
    from known_members

    union all

    select
{{ column_list }}
    from special_members
{% if flag_vanished %}
    union all

    select
{{ column_list }}
    from vanished_members
{% endif %}
)

select * from final
    {%- endset -%}
    {{ return(sql) }}
{% endmacro %}
