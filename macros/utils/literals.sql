{#-
    SQL literals built from values that are known while dbt renders, such as
    the invocation id, a node name or a timestamp taken from dbt itself.
-#}


{#-
    A value as a quoted SQL text literal, safe to put into a statement.
    none becomes the bare word null.
-#}
{% macro string_literal(value) %}
    {{ return(adapter.dispatch('string_literal', 'dbt_plainsight')(value)) }}
{% endmacro %}

{% macro default__string_literal(value) %}
    {{ dbt_plainsight.unsupported_adapter('string_literal') }}
{% endmacro %}

{% macro fabric__string_literal(value) %}
    {{ return(dbt_plainsight._quote_doubling_literal(value)) }}
{% endmacro %}

{% macro sqlserver__string_literal(value) %}
    {{ return(dbt_plainsight._quote_doubling_literal(value)) }}
{% endmacro %}

{% macro duckdb__string_literal(value) %}
    {{ return(dbt_plainsight._quote_doubling_literal(value)) }}
{% endmacro %}

{#- Databricks reads a backslash in a text literal as an escape character. -#}
{% macro databricks__string_literal(value) %}
    {%- if value is none -%}
        {{ return('null') }}
    {%- endif -%}
    {{ return("'" ~ (value | string | replace('\\', '\\\\') | replace("'", "\\'")) ~ "'") }}
{% endmacro %}

{#- Standard SQL: a quote inside the text is written twice. -#}
{% macro _quote_doubling_literal(value) %}
    {%- if value is none -%}
        {{ return('null') }}
    {%- endif -%}
    {{ return("'" ~ (value | string | replace("'", "''")) ~ "'") }}
{% endmacro %}


{#- The current moment as a Python datetime in UTC. -#}
{% macro utc_now() %}
    {#- modules.pytz exposes `utc`, not `UTC`. -#}
    {{ return(modules.datetime.datetime.now(modules.pytz.utc)) }}
{% endmacro %}


{#-
    A Python datetime as an SQL expression of kind datetime, in UTC.
    none becomes a typed null. A datetime without time zone is taken as UTC,
    which is how dbt reports its own timings.
-#}
{% macro timestamp_literal(value) %}
    {%- if value is none -%}
        {{ return(dbt_plainsight.cast_as('null', 'datetime')) }}
    {%- endif -%}
    {%- if value.tzinfo is not none -%}
        {%- set value = value.astimezone(modules.pytz.utc) -%}
    {%- endif -%}
    {{ return(dbt_plainsight.cast_as("'" ~ value.strftime('%Y-%m-%d %H:%M:%S.%f') ~ "'", 'datetime')) }}
{% endmacro %}
