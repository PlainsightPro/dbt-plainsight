{#- Case 10: the lookup options valid_from and valid_to with other column names. -#}
{{ dbt_plainsight.fact(
    source = ref('history__fact_source'),
    key = {'fact_key': 'fact_id'},
    dimensions = [
        {'key': 'member_key_on_date', 'dimension': 'history__dimension_renamed', 'dimension_key': 'member_key',
         'on': {'member_id': 'member_durable_key'}, 'as_of': 'event_date',
         'valid_from': 'valid_start', 'valid_to': 'valid_end'},
        {'key': 'member_key_on_moment', 'dimension': 'history__dimension_renamed', 'dimension_key': 'member_key',
         'on': {'member_id': 'member_durable_key'}, 'as_of': 'event_moment',
         'valid_from': 'valid_start', 'valid_to': 'valid_end'}
    ],
    columns = {'member_code': {'type': 'int', 'expr': 'member_id'}}
) }}
