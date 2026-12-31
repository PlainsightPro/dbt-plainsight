{{ dbt_plainsight.fact(
    source = ref('dimension_fact__src_sales'),
    key    = {'sales_key': 'sale_id'},
    where  = 'qty > 0',
    dimensions = [
        {'key': 'customer_key', 'dimension': 'dimension_fact__dim_customer', 'dimension_key': 'customer_key',
         'on': {'customer_id': 'customer_id'}},
        {'key': 'ship_to_customer_key', 'dimension': 'dimension_fact__dim_customer', 'dimension_key': 'customer_key',
         'on': {'ship_to_id': 'customer_id'}},
        {'key': 'product_key', 'dimension': ref('dim_dimension_fact_product'),
         'on': ['product_code'],
         'not_applicable_when': "ledger = 'X'",
         'unknown_when': "ledger in ('X', 'U')"},
        {'key': 'alt_product_key', 'dimension': 'dim_dimension_fact_product',
         'on': 'product_code',
         'not_applicable_when': false},
        {'key': 'site_key', 'dimension': 'dimension_fact__dim_site', 'dimension_key': 'site_key',
         'on': {'region': 'region', 'site_code': 'site_code'}}
    ],
    dates = {
        'order_date_key': dbt_plainsight.cast_as('order_date', 'date'),
        'ship_date_key': dbt_plainsight.cast_as('ship_date', 'date')
    },
    columns = {
        'qty': 'int',
        'amount': {'type': 'decimal(19,4)', 'expr': 'qty * price'},
        'label': {'type': 'text(50)', 'expr': "concat(customer_id, '-', segment)"}
    }
) }}
