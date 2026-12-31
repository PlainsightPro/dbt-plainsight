{{ dbt_plainsight.fact_incremental(
    source = ref('incremental__src_sales'),
    key = {'sale_key': 'sale_id'},
    watermark = 'changed_at',
    dimensions = [
        {'key': 'incremental_customer_key', 'dimension': 'dim_incremental_customer', 'on': ['customer_code']},
        {'key': 'bill_to_key', 'dimension': 'dim_incremental_customer', 'dimension_key': 'incremental_customer_key',
         'on': {'bill_code': 'customer_code'}, 'not_applicable_when': "bill_kind = 'NONE'"}
    ],
    dates = {'sale_date_key': 'sale_date'},
    columns = {
        'amount': 'decimal(19,4)',
        'double_amount': {'type': 'decimal(19,4)', 'expr': 'amount * 2'},
        'changed_at': 'datetime'
    },
    repair_unknown = false
) }}
