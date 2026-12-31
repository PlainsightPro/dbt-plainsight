{#- The source of the history dimension: the seed with its moments converted. -#}
select
    member_id,
    label,
    city,
    grade,
    phone,
    {{ dbt_plainsight.cast_as('dbt_valid_from', 'datetime') }} as dbt_valid_from,
    {{ dbt_plainsight.cast_as('dbt_valid_to', 'datetime') }} as dbt_valid_to
from {{ ref('history__source_seed') }}
