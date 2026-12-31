{#- Only the member rows that start in the current load: a source that holds changed rows. -#}
select member_id, member_name, status, updated_at
from {{ ref('incremental__src_members') }}
where from_load = {{ incremental__state() }}
