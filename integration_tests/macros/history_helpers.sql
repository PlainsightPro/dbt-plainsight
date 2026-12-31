{#-
    Helpers of the area history. The comparison of a history dimension with an
    expected table works on text, so that both sides have the same types on
    every adapter.
-#}

{#-
    The rows of a history dimension (or of the expected seed) as text columns:
    c1 key, c2 durable key, c3 valid_from, c4 valid_to, c5 is_current, then the
    content columns. is_moment: valid_from and valid_to are moments (a model)
    and not already text in the fixed form (the expected seed).
-#}
{% macro history__projection(relation, key, durable_key, is_moment, content) %}
    {%- set text100 = dbt_plainsight.type_sql('text(100)') -%}
    select
        cast({{ key }} as {{ text100 }}) as c1,
        cast({{ durable_key }} as {{ text100 }}) as c2,
        {% if is_moment -%}
        {{ dbt_plainsight.timestamp_text('valid_from') }} as c3,
        {{ dbt_plainsight.timestamp_text('valid_to') }} as c4,
        {%- else -%}
        cast(valid_from as {{ text100 }}) as c3,
        cast(valid_to as {{ text100 }}) as c4,
        {%- endif %}
        cast(cast(is_current as {{ dbt_plainsight.type_sql('int') }}) as {{ text100 }}) as c5
        {%- for column in content %},
        cast({{ column }} as {{ text100 }}) as c{{ loop.index + 5 }}
        {%- endfor %}
    from {{ relation }}
{% endmacro %}

{#-
    Compares two projections in both directions with except. Result columns
    like it__cases: case_name, actual, expected. A row that is only on one side
    gives actual 1, expected 0 (or the other way round); the last case is the
    row count.
-#}
{% macro history__diff(actual, expected, tag) %}
    select
        concat('{{ tag }} only in actual: ', a.c2, ' ', a.c3) as case_name,
        cast(1 as {{ dbt_plainsight.type_sql('int') }}) as actual,
        cast(0 as {{ dbt_plainsight.type_sql('int') }}) as expected
    from (
        {{ actual }}
        except
        {{ expected }}
    ) a

    union all

    select
        concat('{{ tag }} only in expected: ', e.c2, ' ', e.c3) as case_name,
        cast(0 as {{ dbt_plainsight.type_sql('int') }}) as actual,
        cast(1 as {{ dbt_plainsight.type_sql('int') }}) as expected
    from (
        {{ expected }}
        except
        {{ actual }}
    ) e

    union all

    select
        '{{ tag }} row count' as case_name,
        (select cast(count(*) as {{ dbt_plainsight.type_sql('int') }}) from ({{ actual }}) x) as actual,
        (select cast(count(*) as {{ dbt_plainsight.type_sql('int') }}) from ({{ expected }}) y) as expected
{% endmacro %}

{#- The columns of the dimensions in this area. -#}
{% macro history__columns() %}
    {{ return({
        'label': 'text(50)',
        'city': 'text(50)',
        'grade': 'text(10)',
        'phone': 'text(20)'
    }) }}
{% endmacro %}

{#- Column names of a relation, lower case, comma separated; at run time only. -#}
{% macro history__column_names(relation) %}
    {%- if execute -%}
        {{ return(adapter.get_columns_in_relation(relation) | map(attribute='name') | map('lower') | join(',')) }}
    {%- else -%}
        {{ return('') }}
    {%- endif -%}
{% endmacro %}
