select
    s.sale_id as sale_id,
    {{ dbt_plainsight.dimension_key('c.customer_key') }} as k_none,
    {{ dbt_plainsight.dimension_key('c.customer_key', not_applicable_when='s.customer_id is null') }} as k_na,
    {{ dbt_plainsight.dimension_key('c.customer_key', unknown_when="s.customer_id = 'C3'") }} as k_unknown,
    {{ dbt_plainsight.dimension_key('c.customer_key', not_applicable_when='s.customer_id is null', unknown_when="s.customer_id = 'C3'") }} as k_both
from {{ ref('dimension_fact__src_sales') }} s
left join {{ ref('dimension_fact__dim_customer') }} c
    on c.customer_id = s.customer_id
    and c.customer_key >= 0
