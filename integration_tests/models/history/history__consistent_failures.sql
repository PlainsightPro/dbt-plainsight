{#-
    Case 11: the test macro called as SQL on hand-made bad tables. Failing rows
    per member, with require_current true and false:
      101 gap                        1 / 1
      102 overlap                    1 / 1
      103 valid_from after valid_to  2 / 1  (also no current version)
      104 is_current on a closed one 1 / 1
      105 two current versions       2 / 2  (the first has no end but a successor)
      106 no current version         1 / 0
      107 consistent                 0 / 0
      108 is_current no, no end      1 / 1
-#}
{%- set int = dbt_plainsight.type_sql('int') -%}
{%- set members = [
    [101, 1, 1], [102, 1, 1], [103, 2, 1], [104, 1, 1], [105, 2, 2], [106, 1, 0], [107, 0, 0], [108, 1, 1]
] -%}
with failing_required as (
    {{ dbt_plainsight.test_history_consistent(model=ref('history__bad_periods_typed'), durable_key='durable_key', require_current=true) }}
),

failing_optional as (
    {{ dbt_plainsight.test_history_consistent(model=ref('history__bad_periods_typed'), durable_key='durable_key', require_current=false) }}
)

{% for m in members %}
select
    'member {{ m[0] }} with require_current' as case_name,
    (select cast(count(*) as {{ int }}) from failing_required where member_key = {{ m[0] }}) as actual,
    cast({{ m[1] }} as {{ int }}) as expected
union all
select
    'member {{ m[0] }} without require_current' as case_name,
    (select cast(count(*) as {{ int }}) from failing_optional where member_key = {{ m[0] }}) as actual,
    cast({{ m[2] }} as {{ int }}) as expected
union all
{% endfor %}
select
    'total with require_current' as case_name,
    (select cast(count(*) as {{ int }}) from failing_required) as actual,
    cast({{ members | map(attribute=1) | sum }} as {{ int }}) as expected
union all
select
    'total without require_current' as case_name,
    (select cast(count(*) as {{ int }}) from failing_optional) as actual,
    cast({{ members | map(attribute=2) | sum }} as {{ int }}) as expected
