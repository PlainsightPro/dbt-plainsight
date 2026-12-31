{#- Case 10: lookups with as_of, by a date column and by a datetime column. -#}
{{ dbt_plainsight.fact(
    source = ref('history__fact_source'),
    key = {'fact_key': 'fact_id'},
    dimensions = [
        {'key': 'member_key_on_date', 'dimension': 'history__dimension', 'dimension_key': 'member_key',
         'on': {'member_id': 'member_durable_key'}, 'as_of': 'event_date'},
        {'key': 'member_key_on_moment', 'dimension': 'history__dimension', 'dimension_key': 'member_key',
         'on': {'member_id': 'member_durable_key'}, 'as_of': 'event_moment'}
    ],
    columns = {'member_code': {'type': 'int', 'expr': 'member_id'}}
) }}
