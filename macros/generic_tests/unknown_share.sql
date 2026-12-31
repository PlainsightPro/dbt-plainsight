{#-
    Guards the share of fact rows that point to the member "unknown" (-2) of a
    dimension. A lookup that suddenly fails, or a dimension that is loaded too
    late, shows up here.

    Put it on a dimension key column of a fact:

        columns:
          - name: customer_key
            data_tests:
              - dbt_plainsight.unknown_share            # no unknown rows at all
              - dbt_plainsight.unknown_share:
                  max_percent: 0.5                      # at most 0.5 % of the rows
              - dbt_plainsight.unknown_share:
                  max_rows: 100                         # at most 100 rows

    Arguments
        max_percent  the share of rows that may hold -2, in percent. Default 0.
        max_rows     the number of rows that may hold -2. When given it is used
                     instead of max_percent.

    Fails with one row that shows the counts.
-#}
{% test unknown_share(model, column_name, max_percent=0, max_rows=none) %}

select
    counts.unknown_rows,
    counts.total_rows
from (
    select
        coalesce(sum(case when {{ column_name }} = -2 then 1 else 0 end), 0) as unknown_rows,
        count(*) as total_rows
    from {{ model }}
) counts
{%- if max_rows is not none %}
where counts.unknown_rows > {{ max_rows }}
{%- else %}
where counts.unknown_rows * 100.0 > {{ max_percent }} * counts.total_rows
{%- endif %}

{% endtest %}
