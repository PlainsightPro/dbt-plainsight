{{ dbt_plainsight.dimension_incremental(
    source = ref('incremental__src_customers'),
    key = {'incremental_customer_key': 'customer_no'},
    columns = {'customer_code': 'text(20)', 'customer_name': 'text(50)'}
) }}
