{#- Case 6: an explicit durable key and key name give the same rows. -#}
{%- set content = ['label', 'city', 'grade', 'phone'] -%}
{{ history__diff(
    history__projection(ref('history__dimension_explicit'), 'member_sk', 'member_ref', true, content),
    history__projection(ref('history__expected_dimension'), 'member_key', 'member_durable_key', false, content),
    'explicit'
) }}
