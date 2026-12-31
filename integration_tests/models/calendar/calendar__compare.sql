{#- Cases 1 to 6: every column of the macro's output against the seed written by scripts/expected_calendar.py. -#}
{%- set cases = [
    ['c1', 'calendar__c1_base'],
    ['c2', 'calendar__c2_full'],
    ['c3', 'calendar__c3_fiscal_start'],
    ['c4', 'calendar__c4_fiscal_one'],
    ['c5', 'calendar__c5_outside'],
    ['c6', 'calendar__c6_single']
] -%}
{% for case in cases -%}
{{ calendar__compare(case[0], case[1], case[1] | replace('calendar__c', 'calendar__expected_c')) }}
{% if not loop.last %}union all{% endif %}
{% endfor %}
