{#- Fact rows: a date and a moment per row, converted from text. -#}
select
    fact_id,
    member_id,
    {{ dbt_plainsight.cast_as('event_date', 'date') }} as event_date,
    {{ dbt_plainsight.cast_as('event_moment', 'datetime') }} as event_moment
from {{ ref('history__fact_rows') }}
