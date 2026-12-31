{#-
    Passes when a dimension holds its two special members: exactly one row with
    key -1 (not applicable) and exactly one with key -2 (unknown).

    Put it on the key column of a dimension:

        columns:
          - name: customer_key
            data_tests:
              - dbt_plainsight.special_members

    Written without a CTE, because dbt wraps a test in a subquery and T-SQL
    does not allow a CTE there.
-#}
{% test special_members(model, column_name) %}

select
    counts.not_applicable_rows,
    counts.unknown_rows
from (
    select
        coalesce(sum(case when {{ column_name }} = -1 then 1 else 0 end), 0) as not_applicable_rows,
        coalesce(sum(case when {{ column_name }} = -2 then 1 else 0 end), 0) as unknown_rows
    from {{ model }}
) counts
where counts.not_applicable_rows <> 1
   or counts.unknown_rows <> 1

{% endtest %}
