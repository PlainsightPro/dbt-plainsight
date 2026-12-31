{#- special_value for every kind family and both members, as text. -#}
{%- set kinds = ['text(50)', 'text', 'int', 'bigint', 'decimal(19,4)', 'float', 'smallint', 'boolean', 'date', 'datetime'] -%}
{%- set expected = {
    'text(50)': ["'N/A'", "'UNK'"], 'text': ["'N/A'", "'UNK'"],
    'int': ["'-1.0000'", "'-2.0000'"], 'bigint': ["'-1.0000'", "'-2.0000'"],
    'decimal(19,4)': ["'-1.0000'", "'-2.0000'"], 'float': ["'-1.0000'", "'-2.0000'"],
    'smallint': ["'-1.0000'", "'-2.0000'"],
    'boolean': ["'0'", "'0'"],
    'date': ["'1900-01-01'", "'1900-01-01'"],
    'datetime': ["'1900-01-01 00:00:00.000000'", "'1900-01-01 00:00:00.000000'"]
} -%}
{%- set cases = [] -%}
{%- for kind in kinds -%}
    {%- for member in ['not_applicable', 'unknown'] -%}
        {%- do cases.append([
            kind ~ ' ' ~ member,
            it__as_text(dbt_plainsight.special_value(kind, member), kind),
            expected[kind][loop.index0]
        ]) -%}
    {%- endfor -%}
{%- endfor -%}
{{ it__cases(cases) }}
