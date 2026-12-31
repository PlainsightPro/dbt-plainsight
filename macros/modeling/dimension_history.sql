{#-
    A dimension with history (slowly changing, type 2) that is still rebuilt
    completely at every load.

    The history itself lives in the source: a dbt snapshot of the silver object,
    or any object that holds one row per version with validity columns. This
    macro shapes those versions into a dimension:

        {{ dbt_plainsight.dimension_history(
            source  = ref('ads_salesperson_snapshot'),
            key     = {'salesperson_key': 'salesperson_pk'},
            track   = ['region'],
            columns = {
                'employee_id': 'text(20)',
                'name':        'text(100)',
                'phone':       'text(20)',
                'region':      'text(50)'
            }
        ) }}

    Arguments
        source            a relation (ref, source), or a subquery in parentheses with
                          an alias; it is written directly after `from`
        key               {'<key column>': '<member key of the source>'}. The key column
                          identifies one VERSION and is what facts hold.
        columns           dict in output order; see docs/design.md, "Column specifications"
        track             the columns, by their name in the dimension, whose change opens
                          a new version (type 2). Every other column is type 1 and shows
                          the member's latest value on all its versions.
        durable_key       name of the column that identifies the MEMBER, the same on all
                          its versions. Default: the key column with _key replaced by
                          _durable_key.
        where             a condition on the source
        valid_from        validity columns of the source (default: those of a dbt snapshot)
        valid_to
        valid_to_current  the value the source uses for "still valid" when that is not a
                          missing value (dbt's dbt_valid_to_current), as an SQL expression

    Result columns: the key, the durable key, the columns, valid_from, valid_to,
    is_current, dbt_batch_id.

    Rules
      - Source versions that differ only in type 1 columns are merged into one.
      - A member's first version starts at 1900-01-01, so that every fact date
        finds a version. A later version starts when its first source version did.
      - valid_to is the start of the next version; it is missing on the last one,
        unless the source closed the member. Periods are from inclusive, to
        exclusive. is_current is yes when valid_to is missing.
      - The key is the standard key of the durable key and valid_from in a fixed
        text form, so a rebuild gives the same keys.
      - The special members -1 and -2 start at 1900-01-01, have no end and are
        current.

    The macro sets no materialization; the project does (the standard: table).
-#}
{% macro dimension_history(
    source, key, columns, track, durable_key=none, where=none,
    valid_from='dbt_valid_from', valid_to='dbt_valid_to', valid_to_current=none
) %}
    {%- set macro_name = 'dimension_history' -%}
    {%- set key_spec = dbt_plainsight._key_spec(key, macro_name) -%}
    {%- set cols = dbt_plainsight._normalize_columns(columns, macro_name) -%}
    {%- set col_names = cols | map(attribute='name') | list -%}

    {%- if durable_key is none -%}
        {%- if key_spec.name[-4:] | lower == '_key' -%}
            {%- set durable_key = key_spec.name[:-4] ~ '_durable_key' -%}
        {%- else -%}
            {%- set durable_key = key_spec.name ~ '_durable' -%}
        {%- endif -%}
    {%- endif -%}

    {%- if track is string -%}
        {%- set track = [track] -%}
    {%- endif -%}
    {%- if track is none or track | length == 0 -%}
        {{ dbt_plainsight._fail(macro_name, "'track' must name at least one column whose change opens a new version.") }}
    {%- endif -%}
    {%- for name in track -%}
        {%- if name not in col_names -%}
            {{ dbt_plainsight._fail(macro_name, "'track' names '" ~ name ~ "', which is not one of the columns.") }}
        {%- endif -%}
    {%- endfor -%}

    {%- set names = [key_spec.name, durable_key] + col_names + ['valid_from', 'valid_to', 'is_current', 'dbt_batch_id'] -%}
    {%- do dbt_plainsight._check_unique_names(names, macro_name) -%}

    {#- the end of a source version, with the source's "still valid" value read as missing -#}
    {%- if valid_to_current is not none -%}
        {%- set source_valid_to = 'case when ' ~ valid_to ~ ' = ' ~ valid_to_current ~ ' then null else ' ~ valid_to ~ ' end' -%}
    {%- else -%}
        {%- set source_valid_to = valid_to -%}
    {%- endif -%}

    {%- set version_lines = [
        dbt_plainsight.cast_as(key_spec.expression, 'bigint') ~ ' as ps_member_key',
        dbt_plainsight.cast_as(valid_from, 'datetime') ~ ' as ps_valid_from',
        dbt_plainsight.cast_as(source_valid_to, 'datetime') ~ ' as ps_valid_to'
    ] -%}
    {%- for col in cols -%}
        {%- do version_lines.append(dbt_plainsight.cast_as(col.expression, col.kind) ~ ' as ' ~ col.name) -%}
    {%- endfor -%}

    {%- set window = 'over (partition by ps_member_key order by ps_valid_from)' -%}
    {%- set lag_lines = [] -%}
    {%- set change_conditions = ['ps_version = 1'] -%}
    {%- for name in track -%}
        {%- do lag_lines.append('lag(' ~ name ~ ') ' ~ window ~ ' as ps_previous_' ~ loop.index) -%}
        {%- do change_conditions.append(dbt_plainsight.is_distinct(name, 'ps_previous_' ~ loop.index)) -%}
    {%- endfor -%}

    {%- set latest_lines = ['ps_member_key', 'ps_valid_to as ps_member_end'] -%}
    {%- set start_lines = ['ps_member_key', 'ps_valid_from', 'ps_version'] -%}
    {%- set member_lines = [] -%}
    {%- for name in col_names -%}
        {%- if name in track -%}
            {%- do start_lines.append(name) -%}
            {%- do member_lines.append('p.' ~ name) -%}
        {%- else -%}
            {%- do latest_lines.append(name) -%}
            {%- do member_lines.append('l.' ~ name) -%}
        {%- endif -%}
    {%- endfor -%}

    {%- set first_start = dbt_plainsight.cast_as("'1900-01-01'", 'datetime') -%}
    {%- set period_end = 'coalesce(p.ps_next_start, l.ps_member_end)' -%}
    {%- set version_key = dbt_plainsight.surrogate_key_bigint(
        ['p.ps_member_key', dbt_plainsight.timestamp_text('p.valid_from')]
    ) -%}

    {#- the special members: the usual values, plus the history columns -#}
    {%- set special_values = [
        dbt_plainsight._special_key_values(key_spec.name),
        dbt_plainsight._special_key_values(durable_key)
    ] -%}
    {%- for col in cols -%}
        {%- do special_values.append(dbt_plainsight._special_column_values(col)) -%}
    {%- endfor -%}
    {%- do special_values.append(dbt_plainsight._special_fixed_values('valid_from', first_start)) -%}
    {%- do special_values.append(
        dbt_plainsight._special_fixed_values('valid_to', dbt_plainsight.cast_as('null', 'datetime'))
    ) -%}
    {%- do special_values.append(
        dbt_plainsight._special_fixed_values('is_current', dbt_plainsight.cast_as('1', 'boolean'))
    ) -%}
    {%- do special_values.append(dbt_plainsight._special_batch_values()) -%}

    {%- set column_list = '        ' ~ names | join(',\n        ') -%}

    {%- set sql -%}
with source_rows as (

    select *
    from {{ source }}
    {{ dbt_plainsight._where(where) }}

),

-- one row per source version, every column in its final type
versions as (

    select
        {{ version_lines | join(',\n        ') }}
    from source_rows

),

numbered as (

    select
        v.*,
        row_number() {{ window }} as ps_version,
        row_number() over (partition by ps_member_key order by ps_valid_from desc) as ps_version_from_last,
        {{ lag_lines | join(',\n        ') }}
    from versions v

),

-- the member as it is now: its type 1 columns, and its end when the source closed it
latest as (

    select
        {{ latest_lines | join(',\n        ') }}
    from numbered
    where ps_version_from_last = 1

),

-- the source versions that open a period: a member's first, and every change in a tracked column
starts as (

    select
        {{ start_lines | join(',\n        ') }}
    from numbered
    where {{ change_conditions | join('\n       or ') }}

),

periods as (

    select
        s.*,
        case when s.ps_version = 1 then {{ first_start }} else s.ps_valid_from end as valid_from,
        lead(s.ps_valid_from) over (partition by s.ps_member_key order by s.ps_valid_from) as ps_next_start
    from starts s

),

known_members as (

    select
        {{ version_key }} as {{ key_spec.name }},
        p.ps_member_key as {{ durable_key }},
        {{ member_lines | join(',\n        ') }},
        p.valid_from,
        {{ period_end }} as valid_to,
        {{ dbt_plainsight.cast_as('case when ' ~ period_end ~ ' is null then 1 else 0 end', 'boolean') }} as is_current,
        {{ dbt_plainsight.audit_column() }}
    from periods p
    inner join latest l
        on l.ps_member_key = p.ps_member_key

),

special_members as (

{{ dbt_plainsight._special_members_sql(special_values) }}

),

final as (

    select
{{ column_list }}
    from known_members

    union all

    select
{{ column_list }}
    from special_members

)

select * from final
    {%- endset -%}
    {{ return(sql) }}
{% endmacro %}
