{#- failing rows of the generic tests, called as SQL; 0 passes, 1 fails -#}
{%- set sm = dimension_fact__failing_special -%}
{%- set us = dimension_fact__failing_share -%}
{{ it__cases([
    ['special_members_ok', sm('dimension_fact__sm_ok'), it__text('0')],
    ['special_members_no_unknown', sm('dimension_fact__sm_no_unknown'), it__text('1')],
    ['special_members_no_not_applicable', sm('dimension_fact__sm_no_na'), it__text('1')],
    ['special_members_two_not_applicable', sm('dimension_fact__sm_two_na'), it__text('1')],
    ['special_members_two_unknown', sm('dimension_fact__sm_two_unknown'), it__text('1')],
    ['special_members_empty_table', sm('dimension_fact__sm_empty'), it__text('1')],
    ['unknown_share_default_with_unknown', us('dimension_fact__us_ten_two'), it__text('1')],
    ['unknown_share_default_without_unknown', us('dimension_fact__us_clean'), it__text('0')],
    ['unknown_share_default_empty_table', us('dimension_fact__us_empty'), it__text('0')],
    ['unknown_share_percent_at_limit', us('dimension_fact__us_ten_two', max_percent=20), it__text('0')],
    ['unknown_share_percent_just_over', us('dimension_fact__us_ten_two', max_percent=19.9), it__text('1')],
    ['unknown_share_percent_above', us('dimension_fact__us_ten_two', max_percent=25), it__text('0')],
    ['unknown_share_rows_at_limit', us('dimension_fact__us_ten_two', max_rows=2), it__text('0')],
    ['unknown_share_rows_just_over', us('dimension_fact__us_ten_two', max_rows=1), it__text('1')],
    ['unknown_share_rows_wins_over_percent', us('dimension_fact__us_ten_two', max_percent=0, max_rows=2), it__text('0')]
]) }}
