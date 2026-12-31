{#- Cases 7 and 8 and the run column: properties of the output that need no seed. -#}
{%- set c1 = ref('calendar__c1_base') -%}
{%- set c7 = ref('calendar__c7_long') -%}
{%- set role = ref('calendar__role_order') -%}
{%- set text10 = 'text(10)' -%}
{%- set brussels_today = run_started_at.astimezone(modules.pytz.timezone('Europe/Brussels')).strftime('%Y-%m-%d') -%}
{%- set as_int = dbt_plainsight.cast_as -%}
{%- set checks = [
    ['c7_rows', 'count(*)', '36525', c7],
    ['c7_date_key_distinct', 'count(distinct date_key)', '36525', c7],
    ['c7_first_date', 'min(' ~ as_int('calendar_date', text10) ~ ')', "'2000-01-01'", c7],
    ['c7_last_date', 'max(' ~ as_int('calendar_date', text10) ~ ')', "'2099-12-31'", c7],
    ['c7_current_day_rows', 'sum(' ~ as_int('is_current_day', 'int') ~ ')', '1', c7],
    ['c7_current_day_date',
        'max(case when ' ~ as_int('is_current_day', 'int') ~ ' = 1 then ' ~ as_int('calendar_date', text10) ~ ' end)',
        "'" ~ brussels_today ~ "'", c7],
    ['c7_relative_day_zero_rows', 'sum(case when relative_day = 0 then 1 else 0 end)', '1', c7],
    ['c7_relative_day_distinct', 'count(distinct relative_day)', '36525', c7],
    ['c7_relative_day_span', 'max(relative_day) - min(relative_day) + 1', '36525', c7],
    ['c8_rows', 'count(*)', '385', c1],
    ['c8_date_key_distinct', 'count(distinct date_key)', '385', c1],
    ['c8_first_date', 'min(' ~ as_int('calendar_date', text10) ~ ')', "'2019-12-23'", c1],
    ['c8_last_date', 'max(' ~ as_int('calendar_date', text10) ~ ')', "'2021-01-10'", c1],
    ['role_rows', 'count(*)', '385', role],
    ['role_date_key_distinct', 'count(distinct order_date_key)', '385', role],
    ['role_first_date', 'min(' ~ as_int('order_date', text10) ~ ')', "'2019-12-23'", role],
    ['role_highest_iso_week', 'max(order_iso_week_number)', '53', role],
    ['role_month_names', 'count(distinct order_month_name)', '12', role],
    ['role_batch_value', 'max(dbt_batch_id)', "'" ~ invocation_id ~ "'", role],
    ['batch_distinct', 'count(distinct dbt_batch_id)', '1', c1],
    ['batch_value', 'max(dbt_batch_id)', "'" ~ invocation_id ~ "'", c1]
] -%}
{% for check in checks -%}
{{ calendar__check(check[0], check[1], check[2], check[3]) }}
union all
{% endfor -%}
{#- A day without a following day exists once (the last one): no gaps. -#}
{{ calendar__check(
    'c8_days_without_next_day',
    'count(*)',
    '1',
    c1 ~ ' as a left join ' ~ c1 ~ ' as b on b.calendar_date = ' ~ dbt_plainsight.add_days('a.calendar_date', '1') ~ ' where b.calendar_date is null'
) }}
