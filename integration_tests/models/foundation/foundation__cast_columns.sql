{#-
    The type of every column of foundation__cast_target, as the database
    reports it, and its size details (length, precision, scale).
-#}
{%- set rel = ref('foundation__cast_target') -%}
{%- set expected_type = {
    'duckdb':    {'text_50': 'varchar', 'text': 'varchar', 'int': 'integer', 'bigint': 'bigint',
                  'decimal': 'decimal(19,4)', 'float': 'double', 'date': 'date', 'datetime': 'timestamp',
                  'boolean': 'boolean'},
    'sqlserver': {'text_50': 'varchar', 'text': 'varchar', 'int': 'int', 'bigint': 'bigint',
                  'decimal': 'decimal', 'float': 'float', 'date': 'date', 'datetime': 'datetime2',
                  'boolean': 'bit'}
}[target.type] -%}
{#- Sizes: only the ones a kind defines. DuckDB reports no length for a text and no precision for a moment. -#}
{%- set text20 = dbt_plainsight.type_sql('text(20)') -%}
{%- set detail_expr = {
    'text_50': 'cast(character_maximum_length as ' ~ text20 ~ ')',
    'text': 'cast(character_maximum_length as ' ~ text20 ~ ')',
    'decimal': "concat(numeric_precision, ',', numeric_scale)",
    'datetime': 'cast(datetime_precision as ' ~ text20 ~ ')'
} -%}
{%- set expected_detail = {
    'duckdb':    {'text_50': none, 'text': none, 'decimal': '19,4', 'datetime': none},
    'sqlserver': {'text_50': '50', 'text': '-1', 'decimal': '19,4', 'datetime': '6'}
}[target.type] -%}

{%- set cases = [] -%}
{%- for kind, native in expected_type.items() -%}
    {%- set where_clause = "table_schema = '" ~ rel.schema ~ "' and table_name = '" ~ rel.identifier ~ "' and column_name = 'k_" ~ kind ~ "'" -%}
    {%- do cases.append([
        'type_' ~ kind,
        '(select lower(cast(data_type as ' ~ text20 ~ ')) from information_schema.columns where ' ~ where_clause ~ ')',
        "'" ~ native ~ "'"
    ]) -%}
{%- endfor -%}
{%- for kind, expr in detail_expr.items() -%}
    {%- set where_clause = "table_schema = '" ~ rel.schema ~ "' and table_name = '" ~ rel.identifier ~ "' and column_name = 'k_" ~ kind ~ "'" -%}
    {%- set want = expected_detail[kind] -%}
    {%- do cases.append([
        'detail_' ~ kind,
        '(select ' ~ expr ~ ' from information_schema.columns where ' ~ where_clause ~ ')',
        ("'" ~ want ~ "'") if want is not none else ('cast(null as ' ~ text20 ~ ')')
    ]) -%}
{%- endfor -%}

{{ it__cases(cases) }}
