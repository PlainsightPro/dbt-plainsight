{#- The source members as they are in the current load. -#}
select
    member_id,
    member_name,
    status,
    {{ dbt_plainsight.cast_as('updated_at', 'datetime') }} as updated_at,
    from_load
from {{ ref('incremental__src_member') }}
where {{ incremental__in_state() }}
