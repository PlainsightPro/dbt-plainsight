{{ dbt_plainsight.dimension(
    source  = "(select customer_pk, customer_id from " ~ ref('dimension_fact__src_customer') ~ " where customer_pk = 1"
              ~ " union all select customer_pk, customer_id from " ~ ref('dimension_fact__src_customer') ~ " where customer_pk = 1) dup_src",
    key     = {'dup_key': 'customer_pk'},
    columns = {'customer_id': 'text(50)'}
) }}
