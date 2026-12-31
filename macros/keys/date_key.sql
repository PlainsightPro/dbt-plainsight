{#-
    The key of a date: the day as a whole number yyyymmdd, for example 20250315.
    A missing date gives a missing key, as the gold standard prescribes: a date
    dimension has no special members.

    Usage:
        select {{ dbt_plainsight.date_key('order_date') }} as order_date_key
-#}
{% macro date_key(date_expression) %}
    {{ return(
        'cast(year(' ~ date_expression ~ ') * 10000 + month(' ~ date_expression ~ ') * 100 + day('
        ~ date_expression ~ ') as int)'
    ) }}
{% endmacro %}
