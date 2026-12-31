{{ dbt_plainsight.date_dimension(
    role    = 'ship',
    source  = ref('dimension_fact__calendar'),
    columns = ['calendar_date', 'date_key', 'month_name', 'dbt_batch_id']
) }}
