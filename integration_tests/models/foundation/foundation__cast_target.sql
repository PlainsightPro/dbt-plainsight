{#- One column per portable kind, read back from information_schema by foundation__cast_columns. -#}
select
    {{ dbt_plainsight.cast_as("'abc'", 'text(50)') }} as k_text_50,
    {{ dbt_plainsight.cast_as("'abc'", 'text') }} as k_text,
    {{ dbt_plainsight.cast_as("'1'", 'int') }} as k_int,
    {{ dbt_plainsight.cast_as("'1'", 'bigint') }} as k_bigint,
    {{ dbt_plainsight.cast_as("'1'", 'decimal(19,4)') }} as k_decimal,
    {{ dbt_plainsight.cast_as("'1'", 'float') }} as k_float,
    {{ dbt_plainsight.cast_as("'2025-03-15'", 'date') }} as k_date,
    {{ dbt_plainsight.cast_as("'2025-03-15 10:11:12'", 'datetime') }} as k_datetime,
    {{ dbt_plainsight.cast_as('1', 'boolean') }} as k_boolean
