{#-
    Portable column kinds.

    The generator macros take the type of a column as a small portable
    vocabulary, so that one model definition means the same on every adapter:

        kind            fabric / sqlserver   databricks      duckdb
        text(50)        varchar(50)          string          varchar
        text            varchar(max)         string          varchar
        int             int                  int             integer
        bigint          bigint               bigint          bigint
        decimal(19,4)   decimal(19,4)        decimal(19,4)   decimal(19,4)
        float           float                double          double
        date            date                 date            date
        datetime        datetime2(6)         timestamp       timestamp
        boolean         bit                  boolean         boolean

    text(n) cuts a longer text off at n on every adapter (see cast_as). On T-SQL
    n counts bytes, as varchar does; on DuckDB and Databricks it counts
    characters. The two only differ for characters outside ASCII.

    Anything else is taken as a native type of the platform and passed through
    unchanged, for example nvarchar(100) or smallint.
-#}


{#-
    Reads a kind or native type into its parts.

    Returns a dict:
        raw      the type as written
        base     lower-case name without size, e.g. 'text', 'decimal', 'nvarchar'
        p1, p2   size parts as strings, or none ('max' is possible for p1)
        portable true when base is one of the portable kinds
        family   text | number | boolean | date | datetime | unknown
-#}
{% macro parse_type(kind) %}
    {%- set raw = kind | string | trim -%}
    {%- set match = modules.re.match(
        '^([a-z_][a-z0-9_ ]*?)[ ]*(?:[(][ ]*([0-9]+|max)[ ]*(?:,[ ]*([0-9]+)[ ]*)?[)])?$',
        raw | lower
    ) -%}
    {%- if match is none -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight: cannot read the column type '" ~ raw ~ "'.") }}
    {%- endif -%}

    {%- set base = match.group(1) | trim -%}
    {%- set portable = base in ['text', 'int', 'bigint', 'decimal', 'float', 'date', 'datetime', 'boolean'] -%}

    {%- if base in ['text', 'varchar', 'nvarchar', 'char', 'nchar', 'string', 'character varying', 'bpchar'] -%}
        {%- set family = 'text' -%}
    {%- elif base in ['int', 'integer', 'bigint', 'smallint', 'tinyint', 'hugeint', 'long', 'short', 'byte',
                      'decimal', 'numeric', 'float', 'double', 'double precision', 'real', 'money', 'smallmoney'] -%}
        {%- set family = 'number' -%}
    {%- elif base in ['boolean', 'bool', 'bit'] -%}
        {%- set family = 'boolean' -%}
    {%- elif base == 'date' -%}
        {%- set family = 'date' -%}
    {%- elif base in ['datetime', 'datetime2', 'smalldatetime', 'datetimeoffset', 'timestamp', 'timestamp_ntz',
                      'timestamp_ltz', 'timestamptz', 'timestamp with time zone', 'timestamp without time zone'] -%}
        {%- set family = 'datetime' -%}
    {%- else -%}
        {%- set family = 'unknown' -%}
    {%- endif -%}

    {{ return({
        'raw': raw,
        'base': base,
        'p1': match.group(2),
        'p2': match.group(3),
        'portable': portable,
        'family': family
    }) }}
{% endmacro %}


{#- The native type of the active adapter for a kind. -#}
{% macro type_sql(kind) %}
    {{ return(adapter.dispatch('type_sql', 'dbt_plainsight')(kind)) }}
{% endmacro %}

{% macro default__type_sql(kind) %}
    {{ dbt_plainsight.unsupported_adapter('type_sql') }}
{% endmacro %}

{% macro fabric__type_sql(kind) %}
    {{ return(dbt_plainsight.tsql__type_sql(kind)) }}
{% endmacro %}

{% macro sqlserver__type_sql(kind) %}
    {{ return(dbt_plainsight.tsql__type_sql(kind)) }}
{% endmacro %}

{% macro tsql__type_sql(kind) %}
    {%- set t = dbt_plainsight.parse_type(kind) -%}
    {%- if not t.portable -%}
        {{ return(t.raw) }}
    {%- elif t.base == 'text' -%}
        {{ return('varchar(' ~ (t.p1 if t.p1 else 'max') ~ ')') }}
    {%- elif t.base == 'decimal' -%}
        {{ return(dbt_plainsight._decimal_sql(t)) }}
    {%- elif t.base == 'datetime' -%}
        {{ return('datetime2(6)') }}
    {%- elif t.base == 'boolean' -%}
        {{ return('bit') }}
    {%- else -%}
        {#- int, bigint, float, date -#}
        {{ return(t.base) }}
    {%- endif -%}
{% endmacro %}

{% macro duckdb__type_sql(kind) %}
    {%- set t = dbt_plainsight.parse_type(kind) -%}
    {%- if not t.portable -%}
        {{ return(t.raw) }}
    {%- elif t.base == 'text' -%}
        {{ return('varchar') }}
    {%- elif t.base == 'int' -%}
        {{ return('integer') }}
    {%- elif t.base == 'decimal' -%}
        {{ return(dbt_plainsight._decimal_sql(t)) }}
    {%- elif t.base == 'float' -%}
        {{ return('double') }}
    {%- elif t.base == 'datetime' -%}
        {{ return('timestamp') }}
    {%- else -%}
        {#- bigint, date, boolean -#}
        {{ return(t.base) }}
    {%- endif -%}
{% endmacro %}

{% macro databricks__type_sql(kind) %}
    {%- set t = dbt_plainsight.parse_type(kind) -%}
    {%- if not t.portable -%}
        {{ return(t.raw) }}
    {%- elif t.base == 'text' -%}
        {{ return('string') }}
    {%- elif t.base == 'decimal' -%}
        {{ return(dbt_plainsight._decimal_sql(t)) }}
    {%- elif t.base == 'float' -%}
        {{ return('double') }}
    {%- elif t.base == 'datetime' -%}
        {{ return('timestamp') }}
    {%- else -%}
        {#- int, bigint, date, boolean -#}
        {{ return(t.base) }}
    {%- endif -%}
{% endmacro %}

{% macro _decimal_sql(t) %}
    {%- if t.p1 and t.p2 -%}
        {{ return('decimal(' ~ t.p1 ~ ', ' ~ t.p2 ~ ')') }}
    {%- elif t.p1 -%}
        {{ return('decimal(' ~ t.p1 ~ ')') }}
    {%- else -%}
        {{ return('decimal') }}
    {%- endif -%}
{% endmacro %}


{#-
    Converts an SQL expression to a kind.

    The one place where the adapters behave differently is a text with a size:
    T-SQL cuts a longer text off when it casts to varchar(n), DuckDB ignores
    the size and Databricks has no sized string. The package makes all of them
    cut off, because the gold standard says a size on a text always does.

    A yes/no value must be given as 1 or 0 (case when ... then 1 else 0 end):
    T-SQL has no boolean expression that can be cast.
-#}
{% macro cast_as(expression, kind) %}
    {{ return(adapter.dispatch('cast_as', 'dbt_plainsight')(expression, kind)) }}
{% endmacro %}

{% macro default__cast_as(expression, kind) %}
    {{ dbt_plainsight.unsupported_adapter('cast_as') }}
{% endmacro %}

{% macro fabric__cast_as(expression, kind) %}
    {{ return(dbt_plainsight.tsql__cast_as(expression, kind)) }}
{% endmacro %}

{% macro sqlserver__cast_as(expression, kind) %}
    {{ return(dbt_plainsight.tsql__cast_as(expression, kind)) }}
{% endmacro %}

{% macro tsql__cast_as(expression, kind) %}
    {{ return('cast(' ~ expression ~ ' as ' ~ dbt_plainsight.type_sql(kind) ~ ')') }}
{% endmacro %}

{% macro duckdb__cast_as(expression, kind) %}
    {{ return(dbt_plainsight._cast_with_left(expression, kind)) }}
{% endmacro %}

{% macro databricks__cast_as(expression, kind) %}
    {{ return(dbt_plainsight._cast_with_left(expression, kind)) }}
{% endmacro %}

{#- cast, plus left(..., n) for a portable text with a size. -#}
{% macro _cast_with_left(expression, kind) %}
    {%- set t = dbt_plainsight.parse_type(kind) -%}
    {%- set casted = 'cast(' ~ expression ~ ' as ' ~ dbt_plainsight.type_sql(kind) ~ ')' -%}
    {%- if t.portable and t.base == 'text' and t.p1 and t.p1 != 'max' -%}
        {{ return('left(' ~ casted ~ ', ' ~ t.p1 ~ ')') }}
    {%- else -%}
        {{ return(casted) }}
    {%- endif -%}
{% endmacro %}


{#-
    The value a column holds in one of the two special members of a dimension.

    member is 'not_applicable' (key -1) or 'unknown' (key -2). The value follows
    from the family of the kind, as the gold standard prescribes:

        text      'N/A'        'UNK'
        number    -1           -2
        boolean   no           no
        date      1900-01-01   1900-01-01
        datetime  1900-01-01   1900-01-01
-#}
{% macro special_value(kind, member) %}
    {%- if member not in ['not_applicable', 'unknown'] -%}
        {{ exceptions.raise_compiler_error(
            "dbt_plainsight.special_value: member must be 'not_applicable' or 'unknown', got '" ~ member ~ "'."
        ) }}
    {%- endif -%}
    {%- set t = dbt_plainsight.parse_type(kind) -%}
    {%- set is_na = (member == 'not_applicable') -%}

    {%- if t.family == 'text' -%}
        {%- set value = "'N/A'" if is_na else "'UNK'" -%}
    {%- elif t.family == 'number' -%}
        {%- set value = '-1' if is_na else '-2' -%}
    {%- elif t.family == 'boolean' -%}
        {%- set value = '0' -%}
    {%- elif t.family in ['date', 'datetime'] -%}
        {%- set value = "'1900-01-01'" -%}
    {%- else -%}
        {{ exceptions.raise_compiler_error(
            "dbt_plainsight: no special member value is defined for the type '" ~ t.raw
            ~ "'. Give the column its own 'not_applicable' and 'unknown' values."
        ) }}
    {%- endif -%}

    {{ return(dbt_plainsight.cast_as(value, kind)) }}
{% endmacro %}
