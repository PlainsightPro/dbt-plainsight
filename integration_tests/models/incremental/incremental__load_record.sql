{#- One row per load: its number, the invocation id and the start moment of the run. -#}
{{ config(materialized='incremental', incremental_strategy='append') }}

select
    cast({{ incremental__load() }} as {{ dbt_plainsight.type_sql('int') }}) as load,
    {{ dbt_plainsight.batch_id() }} as invocation_id,
    {{ dbt_plainsight.timestamp_literal(run_started_at) }} as started_at
