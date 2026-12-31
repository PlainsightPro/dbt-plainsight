{#- The native type name type_sql gives for every portable kind. -#}
{%- set expected = {
    'duckdb': {
        'text(50)': 'varchar', 'text': 'varchar', 'int': 'integer', 'bigint': 'bigint',
        'decimal(19,4)': 'decimal(19, 4)', 'float': 'double', 'date': 'date',
        'datetime': 'timestamp', 'boolean': 'boolean', 'smallint': 'smallint'
    },
    'sqlserver': {
        'text(50)': 'varchar(50)', 'text': 'varchar(max)', 'int': 'int', 'bigint': 'bigint',
        'decimal(19,4)': 'decimal(19, 4)', 'float': 'float', 'date': 'date',
        'datetime': 'datetime2(6)', 'boolean': 'bit', 'smallint': 'smallint'
    }
}[target.type] -%}
{%- set cases = [] -%}
{%- for kind, native in expected.items() -%}
    {%- do cases.append([kind, "'" ~ dbt_plainsight.type_sql(kind) ~ "'", "'" ~ native ~ "'"]) -%}
{%- endfor -%}
{{ it__cases(cases) }}
