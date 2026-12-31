{#-
    Reading and checking the arguments the generators share.
    Everything here is internal to the package.
-#}


{#- Stops with a message that names the macro the user called. -#}
{% macro _fail(macro_name, message) %}
    {{ exceptions.raise_compiler_error("dbt_plainsight." ~ macro_name ~ ": " ~ message) }}
{% endmacro %}


{#-
    A key argument: {'<column>': '<source column or expression>'}, or just a
    name when the source column is called the same.
    Returns {'name': ..., 'expression': ...}.
-#}
{% macro _key_spec(key, macro_name, argument='key') %}
    {%- if key is string -%}
        {{ return({'name': key, 'expression': key}) }}
    {%- endif -%}
    {%- if key is not mapping or key | length != 1 -%}
        {{ dbt_plainsight._fail(
            macro_name,
            "'" ~ argument ~ "' must be one entry, {'<column>': '<source column or expression>'}, got " ~ key ~ "."
        ) }}
    {%- endif -%}
    {%- for name, expression in key.items() -%}
        {{ return({'name': name, 'expression': expression | string}) }}
    {%- endfor -%}
{% endmacro %}


{#-
    The columns argument as a list of dicts, in the order given:
        name, kind, expression, not_applicable, unknown
    expression is the source column or SQL expression the column is built from.
-#}
{% macro _normalize_columns(columns, macro_name) %}
    {%- if columns is not mapping -%}
        {{ dbt_plainsight._fail(macro_name, "'columns' must be a dict of column name to type or specification.") }}
    {%- endif -%}

    {%- set allowed = ['type', 'from', 'expr', 'not_applicable', 'unknown'] -%}
    {%- set result = [] -%}

    {%- for name, spec in columns.items() -%}
        {%- if spec is string -%}
            {%- do result.append({
                'name': name, 'kind': spec, 'expression': name, 'not_applicable': none, 'unknown': none
            }) -%}
        {%- elif spec is mapping -%}
            {%- for entry in spec.keys() -%}
                {%- if entry not in allowed -%}
                    {{ dbt_plainsight._fail(
                        macro_name,
                        "column '" ~ name ~ "' has the unknown entry '" ~ entry ~ "'. Allowed: " ~ allowed | join(', ') ~ "."
                    ) }}
                {%- endif -%}
            {%- endfor -%}
            {%- if 'type' not in spec -%}
                {{ dbt_plainsight._fail(macro_name, "column '" ~ name ~ "' needs a 'type'.") }}
            {%- endif -%}
            {%- if 'from' in spec and 'expr' in spec -%}
                {{ dbt_plainsight._fail(macro_name, "column '" ~ name ~ "' has both 'from' and 'expr'; give one.") }}
            {%- endif -%}
            {%- do result.append({
                'name': name,
                'kind': spec['type'],
                'expression': spec.get('expr', spec.get('from', name)) | string,
                'not_applicable': spec.get('not_applicable'),
                'unknown': spec.get('unknown')
            }) -%}
        {%- else -%}
            {{ dbt_plainsight._fail(
                macro_name, "column '" ~ name ~ "' must be a type or a dict with at least 'type'."
            ) }}
        {%- endif -%}
        {#- fail early on a type that cannot be read -#}
        {%- do dbt_plainsight.parse_type(result[-1]['kind']) -%}
    {%- endfor -%}

    {{ return(result) }}
{% endmacro %}


{#- Stops when a name occurs twice in the columns an object will get. -#}
{% macro _check_unique_names(names, macro_name) %}
    {%- set seen = [] -%}
    {%- for name in names -%}
        {%- if name | lower in seen -%}
            {{ dbt_plainsight._fail(macro_name, "the column '" ~ name ~ "' would occur twice in the result.") }}
        {%- endif -%}
        {%- do seen.append(name | lower) -%}
    {%- endfor -%}
{% endmacro %}


{#- An optional where clause, on its own line. -#}
{% macro _where(condition) %}
    {%- if condition is none or condition | string | trim == '' -%}
        {{ return('') }}
    {%- endif -%}
    {{ return('where ' ~ condition) }}
{% endmacro %}
