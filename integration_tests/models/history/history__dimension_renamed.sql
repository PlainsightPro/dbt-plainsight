{#- A history dimension with other names for the validity columns. -#}
select
    member_key,
    member_durable_key,
    label,
    city,
    grade,
    phone,
    valid_from as valid_start,
    valid_to as valid_end,
    is_current,
    dbt_batch_id
from {{ ref('history__dimension') }}
