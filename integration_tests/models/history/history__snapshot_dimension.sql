{#- Case 8: a history dimension over a real dbt snapshot. -#}
{{ dbt_plainsight.dimension_history(
    source = ref('history__snapshot_member'),
    key = {'item_key': 'id'},
    columns = {'city': 'text(50)', 'grade': 'text(10)'},
    track = ['city']
) }}
