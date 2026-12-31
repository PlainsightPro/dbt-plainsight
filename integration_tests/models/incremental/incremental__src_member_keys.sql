{#- Every current member key, under another column name. -#}
select member_id as current_member_id
from {{ ref('incremental__src_members') }}
