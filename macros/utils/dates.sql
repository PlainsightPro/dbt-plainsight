{#-
    Date and time expressions that are written differently per adapter.
    Each takes SQL expressions and returns an SQL expression.
-#}


{#- A date plus a whole number of days. -#}
{% macro add_days(date_expression, days) %}
    {{ return(adapter.dispatch('add_days', 'dbt_plainsight')(date_expression, days)) }}
{% endmacro %}

{% macro default__add_days(date_expression, days) %}
    {{ dbt_plainsight.unsupported_adapter('add_days') }}
{% endmacro %}

{% macro fabric__add_days(date_expression, days) %}
    {{ return(dbt_plainsight.tsql__add_days(date_expression, days)) }}
{% endmacro %}

{% macro sqlserver__add_days(date_expression, days) %}
    {{ return(dbt_plainsight.tsql__add_days(date_expression, days)) }}
{% endmacro %}

{% macro tsql__add_days(date_expression, days) %}
    {{ return('dateadd(day, ' ~ days ~ ', ' ~ date_expression ~ ')') }}
{% endmacro %}

{% macro duckdb__add_days(date_expression, days) %}
    {{ return('cast(' ~ date_expression ~ ' + cast(' ~ days ~ ' as integer) as date)') }}
{% endmacro %}

{% macro databricks__add_days(date_expression, days) %}
    {{ return('date_add(' ~ date_expression ~ ', cast(' ~ days ~ ' as int))') }}
{% endmacro %}


{#- The number of the day within its year, 1 to 366. -#}
{% macro day_of_year(date_expression) %}
    {{ return(adapter.dispatch('day_of_year', 'dbt_plainsight')(date_expression)) }}
{% endmacro %}

{% macro default__day_of_year(date_expression) %}
    {{ dbt_plainsight.unsupported_adapter('day_of_year') }}
{% endmacro %}

{% macro fabric__day_of_year(date_expression) %}
    {{ return(dbt_plainsight.tsql__day_of_year(date_expression)) }}
{% endmacro %}

{% macro sqlserver__day_of_year(date_expression) %}
    {{ return(dbt_plainsight.tsql__day_of_year(date_expression)) }}
{% endmacro %}

{% macro tsql__day_of_year(date_expression) %}
    {{ return('datepart(dayofyear, ' ~ date_expression ~ ')') }}
{% endmacro %}

{% macro duckdb__day_of_year(date_expression) %}
    {{ return('dayofyear(' ~ date_expression ~ ')') }}
{% endmacro %}

{% macro databricks__day_of_year(date_expression) %}
    {{ return('dayofyear(' ~ date_expression ~ ')') }}
{% endmacro %}


{#- The last day of the month a date lies in. -#}
{% macro last_day_of_month(date_expression) %}
    {{ return(adapter.dispatch('last_day_of_month', 'dbt_plainsight')(date_expression)) }}
{% endmacro %}

{% macro default__last_day_of_month(date_expression) %}
    {{ dbt_plainsight.unsupported_adapter('last_day_of_month') }}
{% endmacro %}

{% macro fabric__last_day_of_month(date_expression) %}
    {{ return(dbt_plainsight.tsql__last_day_of_month(date_expression)) }}
{% endmacro %}

{% macro sqlserver__last_day_of_month(date_expression) %}
    {{ return(dbt_plainsight.tsql__last_day_of_month(date_expression)) }}
{% endmacro %}

{% macro tsql__last_day_of_month(date_expression) %}
    {{ return('eomonth(' ~ date_expression ~ ')') }}
{% endmacro %}

{% macro duckdb__last_day_of_month(date_expression) %}
    {{ return('last_day(' ~ date_expression ~ ')') }}
{% endmacro %}

{% macro databricks__last_day_of_month(date_expression) %}
    {{ return('last_day(' ~ date_expression ~ ')') }}
{% endmacro %}


{#- The time between two moments in seconds, as decimal(18, 3). -#}
{% macro seconds_between(start_expression, end_expression) %}
    {{ return(adapter.dispatch('seconds_between', 'dbt_plainsight')(start_expression, end_expression)) }}
{% endmacro %}

{% macro default__seconds_between(start_expression, end_expression) %}
    {{ dbt_plainsight.unsupported_adapter('seconds_between') }}
{% endmacro %}

{% macro fabric__seconds_between(start_expression, end_expression) %}
    {{ return(dbt_plainsight.tsql__seconds_between(start_expression, end_expression)) }}
{% endmacro %}

{% macro sqlserver__seconds_between(start_expression, end_expression) %}
    {{ return(dbt_plainsight.tsql__seconds_between(start_expression, end_expression)) }}
{% endmacro %}

{% macro tsql__seconds_between(start_expression, end_expression) %}
    {{ return(
        'cast(datediff_big(millisecond, ' ~ start_expression ~ ', ' ~ end_expression ~ ') / 1000.0 as decimal(18, 3))'
    ) }}
{% endmacro %}

{% macro duckdb__seconds_between(start_expression, end_expression) %}
    {{ return(
        "cast(date_diff('millisecond', " ~ start_expression ~ ', ' ~ end_expression ~ ') / 1000.0 as decimal(18, 3))'
    ) }}
{% endmacro %}

{% macro databricks__seconds_between(start_expression, end_expression) %}
    {{ return(
        'cast((unix_millis(' ~ end_expression ~ ') - unix_millis(' ~ start_expression ~ ')) / 1000.0 as decimal(18, 3))'
    ) }}
{% endmacro %}


{#-
    A moment as text in one fixed form on every adapter:
    yyyy-mm-dd hh:mi:ss.ffffff (26 characters).

    Needed wherever a moment becomes part of a key, because a plain cast to
    text renders the fraction of a second differently per platform.
-#}
{% macro timestamp_text(expression) %}
    {{ return(adapter.dispatch('timestamp_text', 'dbt_plainsight')(expression)) }}
{% endmacro %}

{% macro default__timestamp_text(expression) %}
    {{ dbt_plainsight.unsupported_adapter('timestamp_text') }}
{% endmacro %}

{% macro fabric__timestamp_text(expression) %}
    {{ return(dbt_plainsight.tsql__timestamp_text(expression)) }}
{% endmacro %}

{% macro sqlserver__timestamp_text(expression) %}
    {{ return(dbt_plainsight.tsql__timestamp_text(expression)) }}
{% endmacro %}

{% macro tsql__timestamp_text(expression) %}
    {{ return('convert(varchar(26), cast(' ~ expression ~ ' as datetime2(6)), 121)') }}
{% endmacro %}

{% macro duckdb__timestamp_text(expression) %}
    {{ return("strftime(cast(" ~ expression ~ " as timestamp), '%Y-%m-%d %H:%M:%S.%f')") }}
{% endmacro %}

{% macro databricks__timestamp_text(expression) %}
    {{ return("date_format(cast(" ~ expression ~ " as timestamp), 'yyyy-MM-dd HH:mm:ss.SSSSSS')") }}
{% endmacro %}
