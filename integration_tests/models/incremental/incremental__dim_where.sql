{{ dbt_plainsight.dimension_incremental(
    source = ref('incremental__src_members'),
    key = {'member_key': 'member_id'},
    columns = {'member_name': 'text(50)', 'status': 'text(20)', 'updated_at': 'datetime'},
    flag_deleted = true,
    where = "status = 'active'"
) }}
