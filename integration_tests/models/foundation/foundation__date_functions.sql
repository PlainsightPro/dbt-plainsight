{#- add_days, day_of_year, last_day_of_month, seconds_between, timestamp_text; results compared as text. -#}
{%- set date_type = dbt_plainsight.type_sql('date') -%}
{%- set text50 = dbt_plainsight.type_sql('text(100)') -%}
{{ it__cases([
    ['add_days_forward',   it__text(dbt_plainsight.add_days(it__date('2025-03-15'), 20)),  "'2025-04-04'"],
    ['add_days_backward',  it__text(dbt_plainsight.add_days(it__date('2025-03-15'), -15)), "'2025-02-28'"],
    ['add_days_leap',      it__text(dbt_plainsight.add_days(it__date('2024-02-28'), 2)),   "'2024-03-01'"],
    ['add_days_zero',      it__text(dbt_plainsight.add_days(it__date('2025-03-15'), 0)),   "'2025-03-15'"],
    ['add_days_missing',   it__text(dbt_plainsight.add_days('cast(null as ' ~ date_type ~ ')', 1)), 'cast(null as ' ~ text50 ~ ')'],
    ['day_of_year_mar_15', it__text(dbt_plainsight.day_of_year(it__date('2025-03-15'))),   "'74'"],
    ['day_of_year_first',  it__text(dbt_plainsight.day_of_year(it__date('2025-01-01'))),   "'1'"],
    ['day_of_year_leap_end', it__text(dbt_plainsight.day_of_year(it__date('2024-12-31'))), "'366'"],
    ['last_day_leap_feb',  it__text(dbt_plainsight.last_day_of_month(it__date('2024-02-10'))), "'2024-02-29'"],
    ['last_day_plain_feb', it__text(dbt_plainsight.last_day_of_month(it__date('2025-02-10'))), "'2025-02-28'"],
    ['last_day_december',  it__text(dbt_plainsight.last_day_of_month(it__date('2025-12-01'))), "'2025-12-31'"],
    ['last_day_30_days',   it__text(dbt_plainsight.last_day_of_month(it__date('2025-04-30'))), "'2025-04-30'"],
    ['seconds_forward',    it__text(dbt_plainsight.seconds_between(it__moment('2025-03-15 10:11:12.000'), it__moment('2025-03-15 10:11:14.500'))), "'2.500'"],
    ['seconds_backward',   it__text(dbt_plainsight.seconds_between(it__moment('2025-03-15 10:11:14.500'), it__moment('2025-03-15 10:11:12.000'))), "'-2.500'"],
    ['seconds_over_day',   it__text(dbt_plainsight.seconds_between(it__moment('2025-03-15 23:59:59.000'), it__moment('2025-03-16 00:00:01.250'))), "'2.250'"],
    ['timestamp_text_half_second', dbt_plainsight.timestamp_text(it__moment('2025-03-15 10:11:12.500')), "'2025-03-15 10:11:12.500000'"],
    ['timestamp_text_whole',       dbt_plainsight.timestamp_text(it__moment('2025-03-15 00:00:00')),     "'2025-03-15 00:00:00.000000'"],
    ['timestamp_text_micro',       dbt_plainsight.timestamp_text(it__moment('2025-03-15 10:11:12.000123')), "'2025-03-15 10:11:12.000123'"],
    ['timestamp_text_missing',     dbt_plainsight.timestamp_text('cast(null as ' ~ dbt_plainsight.type_sql('datetime') ~ ')'), 'cast(null as ' ~ text50 ~ ')']
]) }}
