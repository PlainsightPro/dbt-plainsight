{{ dbt_plainsight.dimension(
    source  = ref('dimension_fact__src_customer'),
    key     = {'customer_key': 'customer_pk'},
    columns = dimension_fact__customer_columns(),
    where   = "status = 'A'"
) }}
