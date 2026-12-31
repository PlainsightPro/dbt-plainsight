{#-
    A fact that is merged on its key instead of rebuilt: after the first load
    only new or changed source rows are read.

        {{ dbt_plainsight.fact_incremental(
            source    = ref('ads_sales_order_line'),
            key       = {'sales_key': 'sales_order_line_pk'},
            watermark = 'line_updated_at',
            dimensions = [
                {'key': 'customer_key', 'dimension': 'dim_customer', 'on': ['customer_id']}
            ],
            dates   = {'order_date_key': 'order_date'},
            columns = {
                'quantity':        'int',
                'net_amount':      'decimal(19,4)',
                'line_updated_at': 'datetime'
            }
        ) }}

    Arguments: those of fact(), with these differences
        key             required: the fact is merged on it
        watermark       required: a column of the fact (its name in `columns`). After the
                        first load only source rows with a higher value than the highest
                        one stored are read. A source row with a missing value there is
                        only read by the first load or a full refresh.
        repair_unknown  default true: a load also re-reads the source rows whose stored
                        fact row holds -2 (unknown) in any dimension key, and looks them
                        up again. A member that arrives late is so picked up without a
                        full refresh.

    Result columns: as fact(). dbt_batch_id names the run that last wrote the row.

    The macro sets materialized='incremental' and unique_key itself. The
    incremental strategy is the adapter's default, or what the project sets.
    A row that is deleted in the source stays in the fact until a full refresh.
-#}
{% macro fact_incremental(
    source, key, watermark, columns, dimensions=none, dates=none, where=none, repair_unknown=true
) %}
    {%- set macro_name = 'fact_incremental' -%}
    {%- if key is none -%}
        {{ dbt_plainsight._fail(macro_name, "'key' is required: the fact is merged on it.") }}
    {%- endif -%}
    {%- set key_spec = dbt_plainsight._key_spec(key, macro_name) -%}
    {%- set col_names = dbt_plainsight._normalize_columns(columns, macro_name) | map(attribute='name') | list -%}
    {%- if watermark is none or watermark not in col_names -%}
        {{ dbt_plainsight._fail(
            macro_name, "'watermark' must name one of the columns, got '" ~ watermark ~ "'."
        ) }}
    {%- endif -%}

    {%- do config(materialized='incremental', unique_key=key_spec.name) -%}

    {%- set driving_filter = none -%}
    {%- if is_incremental() -%}
        {%- set highest = '(select max(t.' ~ watermark ~ ') from ' ~ this ~ ' t)' -%}
        {%- set conditions = [watermark ~ ' > ' ~ highest, highest ~ ' is null'] -%}
        {%- set unknown_keys = [] -%}
        {%- for lookup in (dimensions or []) -%}
            {%- if lookup is mapping and 'key' in lookup -%}
                {%- do unknown_keys.append('t.' ~ lookup['key'] ~ ' = -2') -%}
            {%- endif -%}
        {%- endfor -%}
        {%- if repair_unknown and unknown_keys | length > 0 -%}
            {%- do conditions.append(
                key_spec.name ~ ' in (select t.' ~ key_spec.name ~ ' from ' ~ this ~ ' t where '
                ~ unknown_keys | join(' or ') ~ ')'
            ) -%}
        {%- endif -%}
        {%- set driving_filter = conditions | join('\n       or ') -%}
    {%- endif -%}

    {{ return(dbt_plainsight._fact_sql(macro_name, source, columns, dimensions, dates, key, where, driving_filter)) }}
{% endmacro %}
