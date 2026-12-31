select * from (
    {{ dbt_plainsight.special_members(
        key     = {'customer_key': 'customer_pk'},
        columns = dimension_fact__customer_columns()
    ) }}
) hand_written
