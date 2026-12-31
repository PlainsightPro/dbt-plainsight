{#-
    Helpers shared by the test models of every area. Names are prefixed with
    the area that owns them; these two serve all areas.
-#}

{#-
    A model body from a list of cases. Each case is [name, actual, expected]
    where actual and expected are SQL expressions of the same type.
    Result columns: case_name, actual, expected.
-#}
{% macro it__cases(cases) %}
    {%- for case in cases -%}
        select '{{ case[0] }}' as case_name, {{ case[1] }} as actual, {{ case[2] }} as expected
        {% if not loop.last %}union all{% endif %}
    {% endfor -%}
{% endmacro %}

{#-
    The body of a singular test: the rows of a case model where actual and
    expected differ (missing values compared correctly).
-#}
{% macro it__mismatches(model_name) %}
    select case_name, actual, expected
    from {{ ref(model_name) }}
    where {{ dbt_plainsight.is_distinct('actual', 'expected') }}
{% endmacro %}

{#- A value as text, in a form that is the same on every adapter. -#}
{% macro it__as_text(expression, kind) %}
    {%- set family = dbt_plainsight.parse_type(kind).family -%}
    {%- if family == 'number' -%}
        cast(cast({{ expression }} as {{ dbt_plainsight.type_sql('decimal(19,4)') }}) as {{ dbt_plainsight.type_sql('text(100)') }})
    {%- elif family == 'boolean' -%}
        cast(cast({{ expression }} as {{ dbt_plainsight.type_sql('int') }}) as {{ dbt_plainsight.type_sql('text(100)') }})
    {%- elif family == 'datetime' -%}
        {{ dbt_plainsight.timestamp_text(expression) }}
    {%- else -%}
        cast({{ expression }} as {{ dbt_plainsight.type_sql('text(100)') }})
    {%- endif -%}
{% endmacro %}

{#- A date and a moment from text, in the native type of the adapter. -#}
{% macro it__date(text) %}
    {{ return("cast('" ~ text ~ "' as " ~ dbt_plainsight.type_sql('date') ~ ")") }}
{% endmacro %}

{% macro it__moment(text) %}
    {{ return(dbt_plainsight.cast_as("'" ~ text ~ "'", 'datetime')) }}
{% endmacro %}

{% macro it__text(expression) %}
    {{ return('cast(' ~ expression ~ ' as ' ~ dbt_plainsight.type_sql('text(100)') ~ ')') }}
{% endmacro %}
