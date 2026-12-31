{{ dbt_plainsight.dimension_incremental(
    source = ref('incremental__src_members_changed'),
    key = {'member_key': 'member_id'},
    columns = {'member_name': 'text(50)', 'status': 'text(20)', 'updated_at': 'datetime'},
    flag_deleted = true,
    key_list = ref('incremental__src_member_keys'),
    key_list_key = 'current_member_id'
) }}
