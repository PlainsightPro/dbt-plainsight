{{ dbt_plainsight.dimension_history(
    source = ref('history__source_versions_marker'),
    key = {'member_key': 'member_id'},
    columns = history__columns(),
    track = ['city', 'grade'],
    valid_to_current = dbt_plainsight.cast_as("'9999-12-31 00:00:00'", 'datetime')
) }}
