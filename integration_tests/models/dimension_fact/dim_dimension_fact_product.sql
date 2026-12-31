{{ dbt_plainsight.dimension(
    source  = ref('dimension_fact__src_product'),
    key     = {'dimension_fact_product_key': 'product_pk'},
    columns = {'product_code': 'text(20)', 'product_name': 'text(100)'}
) }}
