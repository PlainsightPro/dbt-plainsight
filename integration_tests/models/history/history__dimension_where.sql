{{ dbt_plainsight.dimension_history(
    source = ref('history__source_versions'),
    key = {'member_key': 'member_id'},
    columns = history__columns(),
    track = ['city', 'grade'],
    where = 'member_id in (12, 13)'
) }}
