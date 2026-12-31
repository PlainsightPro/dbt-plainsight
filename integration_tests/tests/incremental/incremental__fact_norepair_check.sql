{{ incremental__compare(
    incremental__fact_actual('incremental__fact_norepair'),
    'incremental__exp_fact_norepair',
    ['sale_key', 'incremental_customer_key', 'bill_to_key', 'sale_date_key', 'amount', 'double_amount', 'changed_day', 'written_by']
) }}
