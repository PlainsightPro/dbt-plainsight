{#- Expected values come from scripts/expected_keys.py (seed foundation__expected_keys). -#}
{%- set text10 = dbt_plainsight.type_sql('text(10)') -%}
{%- set key = dbt_plainsight.surrogate_key_bigint -%}
{%- set cases = [
    ['lower_abc',        key(["'abc'"])],
    ['upper_abc',        key(["'ABC'"])],
    ['hyphen_inside',    key(["'a-b'"])],
    ['parts_ab_c',       key(["'ab'", "'c'"])],
    ['parts_a_bc',       key(["'a'", "'bc'"])],
    ['missing_and_a',    key(["cast(null as " ~ text10 ~ ")", "'a'"])],
    ['missing_only',     key(["cast(null as " ~ text10 ~ ")"])],
    ['empty_text_only',  key(["cast('' as " ~ text10 ~ ")"])],
    ['empty_text_and_a', key(["cast('' as " ~ text10 ~ ")", "'a'"])],
    ['unicode_text',     key(["'Ünïcödé €'"])],
    ['long_text_300',    key(["'" ~ ('abcdefghij' * 30) ~ "'"])],
    ['integer_123',      key(["cast(123 as " ~ dbt_plainsight.type_sql('int') ~ ")"])]
] -%}

with actual_keys as (
    {% for case in cases -%}
    select '{{ case[0] }}' as case_name, {{ case[1] }} as actual
    {% if not loop.last %}union all{% endif %}
    {% endfor %}
)

select
    a.case_name as case_name,
    a.actual as actual,
    e.expected as expected
from actual_keys as a
left join {{ ref('foundation__expected_keys') }} as e
    on e.case_name = a.case_name
