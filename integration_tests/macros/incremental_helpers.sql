{#-
    Helpers of the area incremental. The loads are driven by the var
    incremental__load (1, 2, 3; 4 is a full refresh of the state of load 3).
-#}

{#- the load number given on the command line -#}
{% macro incremental__load() %}
    {{ return(var('incremental__load', 1) | int) }}
{% endmacro %}

{#- the state of the source: load 4 is a rebuild of the state of load 3 -#}
{% macro incremental__state() %}
    {% set load = incremental__load() %}
    {{ return(3 if load > 3 else load) }}
{% endmacro %}

{#- the condition that says a seeded row exists in the current state of the source -#}
{% macro incremental__in_state() %}
    from_load <= {{ incremental__state() }} and to_load >= {{ incremental__state() }}
{% endmacro %}

{#-
    The rows where the actual rows (a select) and the expected rows of the
    current load (a seed with the column load) differ, in both directions.
    Every column is compared as text; a missing value stays missing.
-#}
{% macro incremental__compare(actual_sql, expected_model, columns) %}
    {%- set text = dbt_plainsight.type_sql('text(200)') -%}
    {%- set casts = [] -%}
    {%- for column in columns -%}
        {%- do casts.append('cast(' ~ column ~ ' as ' ~ text ~ ') as ' ~ column) -%}
    {%- endfor -%}
    {%- set actual_rows -%}
        select {{ casts | join(', ') }} from ({{ actual_sql }}) a
    {%- endset -%}
    {%- set expected_rows -%}
        select {{ casts | join(', ') }} from {{ ref(expected_model) }} e
        where e.load = {{ incremental__load() }}
    {%- endset -%}
    {#- no CTE: a test may be wrapped in a subquery, where T-SQL does not allow one -#}
    select cast('unexpected' as {{ dbt_plainsight.type_sql('text(20)') }}) as side, o.*
    from (
        {{ actual_rows }}
        except
        {{ expected_rows }}
    ) o
    union all
    select cast('missing' as {{ dbt_plainsight.type_sql('text(20)') }}) as side, m.*
    from (
        {{ expected_rows }}
        except
        {{ actual_rows }}
    ) m
{% endmacro %}

{#-
    The rows of a member dimension as the tests compare them. written_by is
    the load whose invocation wrote the row; deleted_in is the load whose
    start moment is the deleted_at of the row.
-#}
{% macro incremental__dim_actual(model, flagged=false) %}
    select
        d.member_key,
        d.member_name,
        d.status,
        {{ dbt_plainsight.cast_as('d.updated_at', 'date') }} as updated_day,
        r.load as written_by
        {%- if flagged %},
        {{ dbt_plainsight.cast_as('d.is_deleted', 'int') }} as is_deleted,
        case when d.deleted_at is null then 0 else 1 end as has_deleted_at,
        x.load as deleted_in
        {%- endif %}
    from {{ ref(model) }} d
    left join {{ ref('incremental__load_record') }} r on r.invocation_id = d.dbt_batch_id
    {%- if flagged %}
    left join {{ ref('incremental__load_record') }} x on x.started_at = d.deleted_at
    {%- endif %}
{% endmacro %}

{% macro incremental__fact_actual(model) %}
    select
        f.sale_key,
        f.incremental_customer_key,
        f.bill_to_key,
        f.sale_date_key,
        f.amount,
        f.double_amount,
        {{ dbt_plainsight.cast_as('f.changed_at', 'date') }} as changed_day,
        r.load as written_by
    from {{ ref(model) }} f
    left join {{ ref('incremental__load_record') }} r on r.invocation_id = f.dbt_batch_id
{% endmacro %}
