{#-
    Checks a history dimension built by dimension_history(). Per member:
      - the periods do not overlap and leave no gap: each ends where the next begins;
      - valid_from lies before valid_to;
      - is_current is yes exactly when valid_to is missing;
      - exactly one version is current (require_current=false allows none, for a
        dimension whose source closes members that no longer exist).

    Put it on the model:

        models:
          - name: dim_salesperson
            data_tests:
              - dbt_plainsight.history_consistent:
                  durable_key: salesperson_durable_key

    Arguments
        durable_key      the column that identifies the member
        valid_from       names of the history columns (defaults: valid_from, valid_to, is_current)
        valid_to
        is_current
        require_current  every member must have a current version (default true)

    Fails with one row per problem: the kind of problem, the member, the start of
    the version. Written without a CTE, because dbt wraps a test in a subquery
    and T-SQL does not allow a CTE there.
-#}
{% test history_consistent(
    model, durable_key, valid_from='valid_from', valid_to='valid_to', is_current='is_current', require_current=true
) %}

{%- set yes = dbt_plainsight.cast_as('1', 'boolean') -%}
{%- set no = dbt_plainsight.cast_as('0', 'boolean') -%}

select
    problems.problem,
    problems.member_key,
    problems.version_start
from (

    select
        'period does not end where the next one starts' as problem,
        ordered.member_key,
        ordered.version_start
    from (
        select
            {{ durable_key }} as member_key,
            {{ valid_from }} as version_start,
            {{ valid_to }} as version_end,
            lead({{ valid_from }}) over (partition by {{ durable_key }} order by {{ valid_from }}) as next_start
        from {{ model }}
    ) ordered
    where ordered.next_start is not null
      and (ordered.version_end is null or ordered.version_end <> ordered.next_start)

    union all

    select
        'valid_from is not before valid_to' as problem,
        {{ durable_key }} as member_key,
        {{ valid_from }} as version_start
    from {{ model }}
    where {{ valid_to }} is not null
      and {{ valid_from }} >= {{ valid_to }}

    union all

    select
        'is_current does not agree with valid_to' as problem,
        {{ durable_key }} as member_key,
        {{ valid_from }} as version_start
    from {{ model }}
    where ({{ valid_to }} is null and {{ is_current }} <> {{ yes }})
       or ({{ valid_to }} is not null and {{ is_current }} <> {{ no }})
       or {{ is_current }} is null

    union all

    select
        'number of current versions is not one' as problem,
        counted.member_key,
        counted.first_start as version_start
    from (
        select
            {{ durable_key }} as member_key,
            min({{ valid_from }}) as first_start,
            sum(case when {{ valid_to }} is null then 1 else 0 end) as current_versions
        from {{ model }}
        group by {{ durable_key }}
    ) counted
    where counted.current_versions > 1
    {%- if require_current %}
       or counted.current_versions = 0
    {%- endif %}

) problems

{% endtest %}
