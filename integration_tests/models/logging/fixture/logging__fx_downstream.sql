{#- Depends on the failing model, so dbt skips it. -#}
select broken_value from {{ ref('logging__fx_broken') }}
