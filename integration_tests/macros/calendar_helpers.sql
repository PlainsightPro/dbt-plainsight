{#- Helpers of the test area calendar. -#}

{#-
    Rows (case_name, actual, expected), all text, that compare one calendar
    model with its seed in both directions: rows only in the output, rows only
    in the seed, and the row counts. The columns compared are those of the
    seed (dbt_batch_id is not among them), in the seed's order. Dates are
    compared as text 'YYYY-MM-DD', yes/no columns as whole numbers.
-#}
{% macro calendar__compare(case, output_model, seed_model) %}
    {%- set output_relation = ref(output_model) -%}
    {%- set seed_relation = ref(seed_model) -%}
    {%- set date_columns = ['calendar_date', 'first_day_of_week', 'first_day_of_month', 'last_day_of_month'] -%}
    {%- set output_columns = [] -%}
    {%- set seed_columns = [] -%}
    {%- if execute -%}
        {%- for column in adapter.get_columns_in_relation(seed_relation) -%}
            {%- set name = column.name | lower -%}
            {%- do seed_columns.append(name) -%}
            {%- if name in date_columns -%}
                {%- do output_columns.append(dbt_plainsight.cast_as(name, 'text(10)') ~ ' as ' ~ name) -%}
            {%- elif name == 'is_weekend' or name.startswith('is_current_') -%}
                {%- do output_columns.append(dbt_plainsight.cast_as(name, 'int') ~ ' as ' ~ name) -%}
            {%- else -%}
                {%- do output_columns.append(name) -%}
            {%- endif -%}
        {%- endfor -%}
    {%- else -%}
        {%- do seed_columns.append('date_key') -%}
        {%- do output_columns.append('date_key') -%}
    {%- endif -%}
    {%- set output_select = 'select ' ~ (output_columns | join(', ')) ~ ' from ' ~ output_relation -%}
    {%- set seed_select = 'select ' ~ (seed_columns | join(', ')) ~ ' from ' ~ seed_relation -%}
    select '{{ case }}_only_in_output' as case_name,
        {{ it__text('count(*)') }} as actual, {{ it__text('0') }} as expected
    from ({{ output_select }} except {{ seed_select }}) as only_output
    union all
    select '{{ case }}_only_in_seed' as case_name,
        {{ it__text('count(*)') }} as actual, {{ it__text('0') }} as expected
    from ({{ seed_select }} except {{ output_select }}) as only_seed
    union all
    select '{{ case }}_row_count' as case_name,
        {{ it__text('(select count(*) from ' ~ output_relation ~ ')') }} as actual,
        {{ it__text('(select count(*) from ' ~ seed_relation ~ ')') }} as expected
{% endmacro %}

{#- One check row: actual and expected are SQL expressions, from_sql the table expression. -#}
{% macro calendar__check(case_name, actual, expected, from_sql) %}
    select '{{ case_name }}' as case_name,
        {{ it__text(actual) }} as actual,
        {{ it__text(expected) }} as expected
    from {{ from_sql }}
{% endmacro %}
