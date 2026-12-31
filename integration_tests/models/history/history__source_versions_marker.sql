{#- The same versions; "still valid" is written as the moment 9999-12-31 instead of missing. -#}
select
    member_id,
    label,
    city,
    grade,
    phone,
    dbt_valid_from,
    coalesce(dbt_valid_to, {{ dbt_plainsight.cast_as("'9999-12-31 00:00:00'", 'datetime') }}) as dbt_valid_to
from {{ ref('history__source_versions') }}
