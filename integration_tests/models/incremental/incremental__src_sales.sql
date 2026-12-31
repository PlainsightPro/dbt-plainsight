select
    sale_id,
    customer_code,
    bill_code,
    bill_kind,
    {{ dbt_plainsight.cast_as('amount', 'decimal(19,4)') }} as amount,
    {{ dbt_plainsight.cast_as('sale_date', 'date') }} as sale_date,
    {{ dbt_plainsight.cast_as('changed_at', 'datetime') }} as changed_at
from {{ ref('incremental__src_sale') }}
where {{ incremental__in_state() }}
