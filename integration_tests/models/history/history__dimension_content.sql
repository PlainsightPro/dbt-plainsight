{#- Cases 1, 2, 3, 5, 6, 7: the whole dimension against the expected seed, in both directions. -#}
{%- set content = ['label', 'city', 'grade', 'phone'] -%}
{{ history__diff(
    history__projection(ref('history__dimension'), 'member_key', 'member_durable_key', true, content),
    history__projection(ref('history__expected_dimension'), 'member_key', 'member_durable_key', false, content),
    'dimension'
) }}
