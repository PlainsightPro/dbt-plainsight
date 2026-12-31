{{ dbt_plainsight.date_dimension(role='order', source=ref('dimension_fact__calendar'), where='date_key >= 20240102') }}
