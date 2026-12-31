{#- Case 4: valid_to_current gives the same dimension as the missing value. -#}
{%- set content = ['label', 'city', 'grade', 'phone'] -%}
{{ history__diff(
    history__projection(ref('history__dimension_marker'), 'member_key', 'member_durable_key', true, content),
    history__projection(ref('history__expected_dimension'), 'member_key', 'member_durable_key', false, content),
    'marker'
) }}
