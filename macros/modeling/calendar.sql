{#-
    A calendar: one row per day from start_date to end_date, both included.

    The macro returns one select statement, so a model body is just the call.
    It sets no materialization. Names of months and weekdays come from lists
    inside the package, not from the language setting of the database, so every
    adapter returns identical rows. The rows are generated from ten digits
    cross-joined five times (at most 99,999 days); no adapter function is
    needed for that.

    Usage (a model file):
        {{ dbt_plainsight.calendar(
            start_date='2015-01-01',
            end_date='2035-12-31',
            languages=['nl', 'fr'],
            fiscal_year_start_month=7,
            relative=true
        ) }}

    Base columns: date_key, calendar_date, calendar_year, semester_number,
    quarter_number, quarter_name, year_quarter, month_number, month_name,
    month_name_short, year_month, year_month_number, day_of_month, day_of_year,
    weekday_number (Monday = 1), weekday_name, weekday_name_short,
    iso_week_number, iso_year, iso_year_week, first_day_of_week,
    first_day_of_month, last_day_of_month, is_weekend. The last column is
    always dbt_batch_id.

    Arguments:
        start_date, end_date       the first and the last day, text 'YYYY-MM-DD';
                                   end must not lie before start; at most
                                   99,999 days
        languages                  none or a list out of 'en', 'nl', 'fr', 'de';
                                   each adds month_name_<lang>,
                                   month_name_short_<lang>, weekday_name_<lang>
                                   and weekday_name_short_<lang>; the unsuffixed
                                   names are English
        fiscal_year_start_month    none or 1 to 12; adds fiscal_year,
                                   fiscal_quarter_number, fiscal_month_number
        fiscal_year_label          'end' (named after the calendar year in which
                                   the fiscal year ends) or 'start'
        relative                   true adds relative_day, relative_week,
                                   relative_month, relative_quarter,
                                   relative_year (0 = current, -1 = previous,
                                   1 = next) and the is_current_* flags
        timezone                   the time zone (a pytz name) in which "today"
                                   is read from the start of the dbt run
        today                      none, or a fixed 'today' as text
                                   'YYYY-MM-DD' for tests and reproducible loads
-#}
{% macro calendar(
    start_date,
    end_date,
    languages=none,
    fiscal_year_start_month=none,
    fiscal_year_label='end',
    relative=false,
    timezone='UTC',
    today=none
) %}
    {%- set start = dbt_plainsight._calendar_date_argument(start_date, 'start_date') -%}
    {%- set end = dbt_plainsight._calendar_date_argument(end_date, 'end_date') -%}
    {%- set days = (end - start).days + 1 -%}
    {%- if days < 1 -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight.calendar: end_date must not lie before start_date.") }}
    {%- endif -%}
    {%- if days > 99999 -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight.calendar: at most 99,999 days are allowed, got " ~ days ~ ".") }}
    {%- endif -%}

    {%- set names = dbt_plainsight._calendar_names() -%}
    {%- if languages is none -%}
        {%- set languages = [] -%}
    {%- endif -%}
    {%- if languages is string or languages is not iterable or languages is mapping -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight.calendar: languages must be a list, for example ['en', 'nl'].") }}
    {%- endif -%}
    {%- for language in languages -%}
        {%- if language not in names -%}
            {{ exceptions.raise_compiler_error(
                "dbt_plainsight.calendar: unknown language '" ~ language ~ "'; choose from " ~ (names.keys() | list | join(', ')) ~ "."
            ) }}
        {%- endif -%}
    {%- endfor -%}
    {%- if (languages | unique | list | length) != (languages | length) -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight.calendar: a language is listed twice.") }}
    {%- endif -%}

    {%- set fiscal = fiscal_year_start_month is not none -%}
    {%- if fiscal -%}
        {%- if not modules.re.match('^[0-9]+$', fiscal_year_start_month | string) or fiscal_year_start_month | int < 1 or fiscal_year_start_month | int > 12 -%}
            {{ exceptions.raise_compiler_error(
                "dbt_plainsight.calendar: fiscal_year_start_month must be a whole number from 1 to 12 or none, got '" ~ fiscal_year_start_month ~ "'."
            ) }}
        {%- endif -%}
        {%- set fiscal_month = fiscal_year_start_month | int -%}
    {%- endif -%}
    {%- if fiscal_year_label not in ['end', 'start'] -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight.calendar: fiscal_year_label must be 'end' or 'start'.") }}
    {%- endif -%}
    {%- if relative is not sameas true and relative is not sameas false -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight.calendar: relative must be true or false.") }}
    {%- endif -%}
    {%- if timezone is not string or timezone not in modules.pytz.all_timezones -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight.calendar: unknown timezone '" ~ timezone ~ "'.") }}
    {%- endif -%}

    {#- Monday = 0 for the first day; the weekday of every row follows from day_number. -#}
    {%- set first_weekday = start.weekday() -%}
    {%- set text10 = dbt_plainsight.type_sql('text(10)') -%}
    {%- set cast_as = dbt_plainsight.cast_as -%}

    {#- Today's numbers, computed here so that SQL only subtracts constants. -#}
    {%- if relative -%}
        {%- if today is none -%}
            {%- set today_date = run_started_at.astimezone(modules.pytz.timezone(timezone)).date() -%}
        {%- else -%}
            {%- set today_date = dbt_plainsight._calendar_date_argument(today, 'today') -%}
        {%- endif -%}
        {%- set today_offset = (today_date - start).days -%}
        {%- set today_week = (today_offset + first_weekday) // 7 -%}
        {%- set today_month = today_date.year * 12 + today_date.month -%}
        {%- set today_quarter = today_date.year * 4 + (today_date.month - 1) // 3 + 1 -%}
    {%- endif -%}

    {%- set days_cte -%}
        digits as (
            select 0 as digit union all select 1 union all select 2 union all select 3 union all select 4
            union all select 5 union all select 6 union all select 7 union all select 8 union all select 9
        ),
        numbers as (
            select d1.digit * 10000 + d2.digit * 1000 + d3.digit * 100 + d4.digit * 10 + d5.digit as day_number
            from digits as d1
            cross join digits as d2
            cross join digits as d3
            cross join digits as d4
            cross join digits as d5
        ),
        days as (
            select
                day_number,
                {{ dbt_plainsight.add_days('cast(' ~ dbt_plainsight.string_literal(start.strftime('%Y-%m-%d')) ~ ' as ' ~ dbt_plainsight.type_sql('date') ~ ')', 'day_number') }} as dt
            from numbers
            where day_number <= {{ days - 1 }}
        )
    {%- endset -%}

    {%- set parts_cte -%}
        parts as (
            select
                day_number,
                dt,
                year(dt) as yr,
                month(dt) as mo,
                day(dt) as dy,
                ((day_number + {{ first_weekday }}) % 7) + 1 as wkd
            from days
        )
    {%- endset -%}

    {%- set thursday_cte -%}
        thursday as (
            select
                day_number,
                dt,
                yr,
                mo,
                dy,
                wkd,
                {{ dbt_plainsight.add_days('dt', '4 - wkd') }} as thu,
                {{ dbt_plainsight.day_of_year('dt') }} as doy,
                cast(floor((mo - 1) / 3.0) as int) + 1 as qtr
            from parts
        )
    {%- endset -%}

    {%- set iso_columns = [
        'day_number', 'dt', 'yr', 'mo', 'dy', 'wkd', 'thu', 'doy', 'qtr',
        'year(thu) as isoy',
        'cast(floor((' ~ dbt_plainsight.day_of_year('thu') ~ ' - 1) / 7.0) as int) + 1 as isow'
    ] -%}
    {%- if fiscal -%}
        {%- do iso_columns.append('((mo - ' ~ fiscal_month ~ ' + 12) % 12) + 1 as fm') -%}
    {%- endif -%}
    {%- if relative -%}
        {%- do iso_columns.append('day_number - ' ~ today_offset ~ ' as rel_day') -%}
        {%- do iso_columns.append('cast(floor((day_number + ' ~ first_weekday ~ ') / 7.0) as int) - ' ~ today_week ~ ' as rel_week') -%}
        {%- do iso_columns.append('(yr * 12 + mo) - ' ~ today_month ~ ' as rel_month') -%}
        {%- do iso_columns.append('(yr * 4 + qtr) - ' ~ today_quarter ~ ' as rel_quarter') -%}
        {%- do iso_columns.append('yr - ' ~ today_date.year ~ ' as rel_year') -%}
    {%- endif -%}
    {%- set iso_cte = 'iso as (select ' ~ (iso_columns | join(', ')) ~ ' from thursday)' -%}

    {#- The output columns, in order. -#}
    {%- set english = names['en'] -%}
    {%- set out = [] -%}
    {%- do out.append(cast_as(dbt_plainsight.date_key('dt'), 'int') ~ ' as date_key') -%}
    {%- do out.append(cast_as('dt', 'date') ~ ' as calendar_date') -%}
    {%- do out.append(cast_as('yr', 'int') ~ ' as calendar_year') -%}
    {%- do out.append(cast_as('case when mo <= 6 then 1 else 2 end', 'int') ~ ' as semester_number') -%}
    {%- do out.append(cast_as('qtr', 'int') ~ ' as quarter_number') -%}
    {%- do out.append(cast_as("concat('Q', cast(qtr as " ~ text10 ~ '))', 'text(2)') ~ ' as quarter_name') -%}
    {%- do out.append(cast_as('concat(cast(yr as ' ~ text10 ~ "), '-Q', cast(qtr as " ~ text10 ~ '))', 'text(7)') ~ ' as year_quarter') -%}
    {%- do out.append(cast_as('mo', 'int') ~ ' as month_number') -%}
    {%- do out.append(cast_as(dbt_plainsight._calendar_name_case('mo', english['months']), 'text(20)') ~ ' as month_name') -%}
    {%- do out.append(cast_as(dbt_plainsight._calendar_name_case('mo', english['months_short']), 'text(10)') ~ ' as month_name_short') -%}
    {%- do out.append(cast_as('concat(cast(yr as ' ~ text10 ~ "), '-', " ~ dbt_plainsight._calendar_pad2('mo') ~ ')', 'text(7)') ~ ' as year_month') -%}
    {%- do out.append(cast_as('yr * 100 + mo', 'int') ~ ' as year_month_number') -%}
    {%- do out.append(cast_as('dy', 'int') ~ ' as day_of_month') -%}
    {%- do out.append(cast_as('doy', 'int') ~ ' as day_of_year') -%}
    {%- do out.append(cast_as('wkd', 'int') ~ ' as weekday_number') -%}
    {%- do out.append(cast_as(dbt_plainsight._calendar_name_case('wkd', english['weekdays']), 'text(20)') ~ ' as weekday_name') -%}
    {%- do out.append(cast_as(dbt_plainsight._calendar_name_case('wkd', english['weekdays_short']), 'text(10)') ~ ' as weekday_name_short') -%}
    {%- do out.append(cast_as('isow', 'int') ~ ' as iso_week_number') -%}
    {%- do out.append(cast_as('isoy', 'int') ~ ' as iso_year') -%}
    {%- do out.append(cast_as('concat(cast(isoy as ' ~ text10 ~ "), '-W', " ~ dbt_plainsight._calendar_pad2('isow') ~ ')', 'text(8)') ~ ' as iso_year_week') -%}
    {%- do out.append(cast_as(dbt_plainsight.add_days('dt', '1 - wkd'), 'date') ~ ' as first_day_of_week') -%}
    {%- do out.append(cast_as(dbt_plainsight.add_days('dt', '1 - dy'), 'date') ~ ' as first_day_of_month') -%}
    {%- do out.append(cast_as(dbt_plainsight.last_day_of_month('dt'), 'date') ~ ' as last_day_of_month') -%}
    {%- do out.append(cast_as('case when wkd >= 6 then 1 else 0 end', 'boolean') ~ ' as is_weekend') -%}

    {%- for language in languages -%}
        {%- set lang = names[language] -%}
        {%- do out.append(cast_as(dbt_plainsight._calendar_name_case('mo', lang['months']), 'text(20)') ~ ' as month_name_' ~ language) -%}
        {%- do out.append(cast_as(dbt_plainsight._calendar_name_case('mo', lang['months_short']), 'text(10)') ~ ' as month_name_short_' ~ language) -%}
        {%- do out.append(cast_as(dbt_plainsight._calendar_name_case('wkd', lang['weekdays']), 'text(20)') ~ ' as weekday_name_' ~ language) -%}
        {%- do out.append(cast_as(dbt_plainsight._calendar_name_case('wkd', lang['weekdays_short']), 'text(10)') ~ ' as weekday_name_short_' ~ language) -%}
    {%- endfor -%}

    {%- if fiscal -%}
        {%- if fiscal_month == 1 -%}
            {%- set fiscal_year = 'yr' -%}
        {%- elif fiscal_year_label == 'end' -%}
            {%- set fiscal_year = 'case when mo >= ' ~ fiscal_month ~ ' then yr + 1 else yr end' -%}
        {%- else -%}
            {%- set fiscal_year = 'case when mo >= ' ~ fiscal_month ~ ' then yr else yr - 1 end' -%}
        {%- endif -%}
        {%- do out.append(cast_as(fiscal_year, 'int') ~ ' as fiscal_year') -%}
        {%- do out.append(cast_as('cast(floor((fm - 1) / 3.0) as int) + 1', 'int') ~ ' as fiscal_quarter_number') -%}
        {%- do out.append(cast_as('fm', 'int') ~ ' as fiscal_month_number') -%}
    {%- endif -%}

    {%- if relative -%}
        {%- for unit in ['day', 'week', 'month', 'quarter', 'year'] -%}
            {%- do out.append(cast_as('rel_' ~ unit, 'int') ~ ' as relative_' ~ unit) -%}
        {%- endfor -%}
        {%- for unit in ['day', 'week', 'month', 'quarter', 'year'] -%}
            {%- do out.append(cast_as('case when rel_' ~ unit ~ ' = 0 then 1 else 0 end', 'boolean') ~ ' as is_current_' ~ unit) -%}
        {%- endfor -%}
    {%- endif -%}
    {%- do out.append(dbt_plainsight.audit_column()) -%}

    {%- set sql -%}
with
{{ days_cte }},
{{ parts_cte }},
{{ thursday_cte }},
{{ iso_cte }},
final as (
    select
        {{ out | join(',\n        ') }}
    from iso
)

select * from final
    {%- endset -%}
    {{ return(sql) }}
{% endmacro %}


{#- A text 'YYYY-MM-DD' as a Python date; stops with a clear message otherwise. -#}
{% macro _calendar_date_argument(value, argument) %}
    {%- set match = modules.re.match('^([0-9]{4})-([0-9]{2})-([0-9]{2})$', value | string) if value is string else none -%}
    {%- if match is none -%}
        {{ exceptions.raise_compiler_error(
            "dbt_plainsight.calendar: " ~ argument ~ " must be a text 'YYYY-MM-DD', got '" ~ value ~ "'."
        ) }}
    {%- endif -%}
    {%- set year = match.group(1) | int -%}
    {%- set month = match.group(2) | int -%}
    {%- set day = match.group(3) | int -%}
    {%- if year < 1000 or year > 9998 or month < 1 or month > 12 -%}
        {{ exceptions.raise_compiler_error(
            "dbt_plainsight.calendar: " ~ argument ~ " '" ~ value ~ "' is not a valid date (years 1000 to 9998)."
        ) }}
    {%- endif -%}
    {%- set first = modules.datetime.date(year, month, 1) -%}
    {%- set next_first = modules.datetime.date(year + 1, 1, 1) if month == 12 else modules.datetime.date(year, month + 1, 1) -%}
    {%- if day < 1 or day > (next_first - first).days -%}
        {{ exceptions.raise_compiler_error(
            "dbt_plainsight.calendar: " ~ argument ~ " '" ~ value ~ "' is not a valid date."
        ) }}
    {%- endif -%}
    {{ return(modules.datetime.datetime.strptime(value, '%Y-%m-%d').date()) }}
{% endmacro %}


{#- A whole number below 100 as two characters, zero-padded. -#}
{% macro _calendar_pad2(expression) %}
    {{ return('right(concat(' ~ "'0'" ~ ', cast(' ~ expression ~ ' as ' ~ dbt_plainsight.type_sql('text(10)') ~ ')), 2)') }}
{% endmacro %}


{#- case <number> when 1 then '<name 1>' ... end. -#}
{% macro _calendar_name_case(number_expression, names) %}
    {%- set parts = ['case ' ~ number_expression] -%}
    {%- for name in names -%}
        {%- do parts.append('when ' ~ loop.index ~ ' then ' ~ dbt_plainsight.string_literal(name)) -%}
    {%- endfor -%}
    {%- do parts.append('end') -%}
    {{ return(parts | join(' ')) }}
{% endmacro %}


{#-
    The names of months and weekdays per language. Adding a language is adding
    one entry here (and its code to the checks in the docs).
-#}
{% macro _calendar_names() %}
    {{ return({
        'en': {
            'months': ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'],
            'months_short': ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
            'weekdays': ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'],
            'weekdays_short': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
        },
        'nl': {
            'months': ['januari', 'februari', 'maart', 'april', 'mei', 'juni', 'juli', 'augustus', 'september', 'oktober', 'november', 'december'],
            'months_short': ['jan', 'feb', 'mrt', 'apr', 'mei', 'jun', 'jul', 'aug', 'sep', 'okt', 'nov', 'dec'],
            'weekdays': ['maandag', 'dinsdag', 'woensdag', 'donderdag', 'vrijdag', 'zaterdag', 'zondag'],
            'weekdays_short': ['ma', 'di', 'wo', 'do', 'vr', 'za', 'zo']
        },
        'fr': {
            'months': ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'],
            'months_short': ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'],
            'weekdays': ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'],
            'weekdays_short': ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.']
        },
        'de': {
            'months': ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'],
            'months_short': ['Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez'],
            'weekdays': ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'],
            'weekdays_short': ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So']
        }
    }) }}
{% endmacro %}
