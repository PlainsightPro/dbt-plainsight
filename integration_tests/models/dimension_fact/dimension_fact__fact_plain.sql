{{ dbt_plainsight.fact(
    source  = ref('dimension_fact__src_sales'),
    dates   = {'order_date_key': dbt_plainsight.cast_as('order_date', 'date')},
    columns = {'qty': 'int'},
    where   = 'qty > 0'
) }}
