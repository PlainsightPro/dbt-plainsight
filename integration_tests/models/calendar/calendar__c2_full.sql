{{ dbt_plainsight.calendar(
    start_date='2019-12-23',
    end_date='2021-01-10',
    languages=['en', 'nl', 'fr', 'de'],
    fiscal_year_start_month=7,
    fiscal_year_label='end',
    relative=true,
    today='2020-06-15'
) }}
