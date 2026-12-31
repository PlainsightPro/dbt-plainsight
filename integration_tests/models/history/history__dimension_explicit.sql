{#- An explicit durable key and key name; a string for track. -#}
{{ dbt_plainsight.dimension_history(
    source = ref('history__source_versions'),
    key = {'member_sk': 'member_id'},
    durable_key = 'member_ref',
    columns = history__columns(),
    track = ['city', 'grade']
) }}
