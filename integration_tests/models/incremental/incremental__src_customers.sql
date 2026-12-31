select customer_no, customer_code, customer_name
from {{ ref('incremental__src_customer') }}
where {{ incremental__in_state() }}
