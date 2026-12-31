{#- A table whose only column is the run column, read back by foundation__audit. -#}
select {{ dbt_plainsight.audit_column() }}
