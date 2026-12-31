{#- Hand-made bad tables, one defect per member. -#}
select
    durable_key,
    {{ dbt_plainsight.cast_as('valid_from', 'datetime') }} as valid_from,
    {{ dbt_plainsight.cast_as('valid_to', 'datetime') }} as valid_to,
    {{ dbt_plainsight.cast_as('is_current', 'boolean') }} as is_current
from {{ ref('history__bad_periods') }}
