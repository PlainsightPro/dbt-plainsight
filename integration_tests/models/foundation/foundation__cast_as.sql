{#- The converted value of cast_as for every portable kind, as text. -#}
{%- set c = dbt_plainsight.cast_as -%}
{%- set t = it__as_text -%}
{{ it__cases([
    ['text_3_cut_off',  t(c("'abcdef'", 'text(3)'), 'text'),          "'abc'"],
    ['text_50_number',  t(c('123', 'text(50)'), 'text'),              "'123'"],
    ['text_50_keeps',   t(c("'abcdef'", 'text(50)'), 'text'),         "'abcdef'"],
    ['text_max',        t(c("'plain'", 'text'), 'text'),              "'plain'"],
    ['int',             t(c("'42'", 'int'), 'int'),                   "'42.0000'"],
    ['bigint',          t(c("'9000000000'", 'bigint'), 'bigint'),     "'9000000000.0000'"],
    ['decimal_19_4',    t(c("'12.34'", 'decimal(19,4)'), 'decimal'),  "'12.3400'"],
    ['float',           t(c("'1.5'", 'float'), 'float'),              "'1.5000'"],
    ['date',            t(c("'2025-03-15'", 'date'), 'date'),         "'2025-03-15'"],
    ['datetime',        t(c("'2025-03-15 10:11:12.500'", 'datetime'), 'datetime'), "'2025-03-15 10:11:12.500000'"],
    ['boolean_1',       t(c('1', 'boolean'), 'boolean'),              "'1'"],
    ['boolean_0',       t(c('0', 'boolean'), 'boolean'),              "'0'"]
]) }}
