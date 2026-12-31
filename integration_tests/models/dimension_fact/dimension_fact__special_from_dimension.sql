select * from {{ ref('dimension_fact__dim_customer') }} where customer_key < 0
