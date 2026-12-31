{#-
    The standard key: a deterministic, case-insensitive bigint that is never
    negative, calculated from one or more parts.

    Every part is cast to text and put in upper case, a missing part becomes the
    sentinel '_surrogate_key_null_', two or more parts are joined with '-', the
    text is hashed with SHA-256 and the first 7 bytes (56 bits) of the digest are
    read as a whole number. The result is the same number on every adapter for
    the same text, so a key calculated in silver matches the one a fact
    calculates in gold, and a rebuild always gives the same keys.

    Changing ANY of these rules changes every key value and means rebuilding
    every object that stores one.

    Things to know:
      - 'abc' and 'ABC' give the same key: two business keys that differ only in
        case are one entity.
      - parts are joined with '-' so ('ab', 'c') and ('a', 'bc') differ, and the
        sentinel keeps (null, 'a') apart from ('', 'a').
      - a part that is not a text (a date, a decimal, a moment) is cast to text
        the way the platform does it, and platforms do that differently. Pass
        text parts when keys must be equal across platforms; for a moment use
        dbt_plainsight.timestamp_text().
      - on SQL Server the hash is taken over the bytes of the database
        collation. Use a UTF-8 collation to get the same keys as the other
        platforms for characters outside ASCII. Upper-casing of a few special
        characters (ß) also differs between platforms.

    Usage:
        select
            {{ dbt_plainsight.surrogate_key_bigint(["'erp'", 'customer_id']) }} as customer_pk,
            ...
-#}
{% macro surrogate_key_bigint(field_list) %}
    {%- if field_list is string -%}
        {%- set field_list = [field_list] -%}
    {%- endif -%}
    {%- if field_list | length == 0 -%}
        {{ exceptions.raise_compiler_error("dbt_plainsight.surrogate_key_bigint needs at least one part.") }}
    {%- endif -%}
    {{ return(adapter.dispatch('surrogate_key_bigint', 'dbt_plainsight')(field_list)) }}
{% endmacro %}

{% macro default__surrogate_key_bigint(field_list) %}
    {{ dbt_plainsight.unsupported_adapter('surrogate_key_bigint') }}
{% endmacro %}

{% macro fabric__surrogate_key_bigint(field_list) %}
    {{ return(dbt_plainsight.tsql__surrogate_key_bigint(field_list)) }}
{% endmacro %}

{% macro sqlserver__surrogate_key_bigint(field_list) %}
    {{ return(dbt_plainsight.tsql__surrogate_key_bigint(field_list)) }}
{% endmacro %}

{#- hashbytes returns binary, so the first 7 bytes are taken directly. -#}
{% macro tsql__surrogate_key_bigint(field_list) %}
    {%- set key_input = dbt_plainsight._surrogate_key_input(field_list, 'varchar(8000)') -%}
    {{ return("convert(bigint, 0x00 + substring(hashbytes('SHA2_256', " ~ key_input ~ "), 1, 7))") }}
{% endmacro %}

{#- sha256 returns hex text: 14 hex characters are the same 7 bytes. -#}
{% macro duckdb__surrogate_key_bigint(field_list) %}
    {%- set key_input = dbt_plainsight._surrogate_key_input(field_list, 'varchar') -%}
    {{ return("cast('0x' || substr(sha256(" ~ key_input ~ "), 1, 14) as bigint)") }}
{% endmacro %}

{% macro databricks__surrogate_key_bigint(field_list) %}
    {%- set key_input = dbt_plainsight._surrogate_key_input(field_list, 'string') -%}
    {{ return("cast(conv(substring(sha2(" ~ key_input ~ ", 256), 1, 14), 16, 10) as bigint)") }}
{% endmacro %}

{#- The text that is hashed: the normalised parts, joined with '-'. -#}
{% macro _surrogate_key_input(field_list, text_type) %}
    {%- set parts = [] -%}
    {%- for field in field_list -%}
        {%- do parts.append(
            "coalesce(upper(cast(" ~ field ~ " as " ~ text_type ~ ")), '_surrogate_key_null_')"
        ) -%}
    {%- endfor -%}
    {%- if parts | length == 1 -%}
        {{ return(parts[0]) }}
    {%- endif -%}
    {#- concat() needs at least two arguments on T-SQL, hence the single-part case above. -#}
    {{ return('concat(' ~ parts | join(", '-', ") ~ ')') }}
{% endmacro %}
