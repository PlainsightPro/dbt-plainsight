{#-
    The settings of the logging framework and the one gate that decides
    whether anything is written. Every setting is a dbt var with the prefix
    dbt_plainsight_; each is read in exactly one macro, here.
-#}

{#- The version of the package. Must equal `version:` in dbt_project.yml (checked by the CI script of the logging area). -#}
{% macro _package_version() %}
    {{ return('0.1.0') }}
{% endmacro %}

{#- 'run_end' or 'hooks'; anything else stops dbt with a compiler error. -#}
{% macro _log_mode() %}
    {%- set mode = var('dbt_plainsight_log_mode', 'run_end') -%}
    {%- if mode not in ['run_end', 'hooks'] -%}
        {{ exceptions.raise_compiler_error(
            "dbt_plainsight_log_mode must be 'run_end' or 'hooks', got '" ~ mode ~ "'."
        ) }}
    {%- endif -%}
    {{ return(mode) }}
{% endmacro %}

{#- The environments that write log rows, always as a list. -#}
{% macro _log_environments() %}
    {%- set environments = var('dbt_plainsight_log_environments', ['accept', 'prod']) -%}
    {%- if environments is string -%}
        {%- set environments = [environments] -%}
    {%- endif -%}
    {{ return(environments) }}
{% endmacro %}

{#- The name of this environment: stored in dim_dbt_batch and compared with the list. -#}
{% macro _environment() %}
    {{ return(var('dbt_plainsight_environment', target.name)) }}
{% endmacro %}

{#- The schema is written into statements unescaped, so it may hold only letters, digits and underscores. -#}
{% macro _log_schema() %}
    {%- set value = var('dbt_plainsight_log_schema', 'meta') -%}
    {%- if modules.re.match('^[A-Za-z0-9_]+$', value | string) is none -%}
        {{ exceptions.raise_compiler_error(
            "dbt_plainsight_log_schema may hold only letters, digits and underscores, got '" ~ value ~ "'."
        ) }}
    {%- endif -%}
    {{ return(value | string) }}
{% endmacro %}

{#- The database is written into statements unescaped: no bracket, quote, semicolon, backtick or line break. -#}
{% macro _log_database() %}
    {%- set value = var('dbt_plainsight_log_database', target.database) | string -%}
    {%- for forbidden in ['[', ']', '"', "'", ';', '`', '\n', '\r'] -%}
        {%- if forbidden in value -%}
            {{ exceptions.raise_compiler_error(
                "dbt_plainsight_log_database may not contain [ ] \" ' ; ` or a line break."
            ) }}
        {%- endif -%}
    {%- endfor -%}
    {{ return(value) }}
{% endmacro %}

{#- The run id of an orchestrator; an empty value is missing (none). -#}
{% macro _external_run_id() %}
    {%- set value = var('dbt_plainsight_external_run_id', env_var('DBT_PLAINSIGHT_EXTERNAL_RUN_ID', '')) -%}
    {%- if value is none or (value | string | trim) == '' -%}
        {{ return(none) }}
    {%- endif -%}
    {{ return(value | string) }}
{% endmacro %}

{#- True while dbt runs one of the commands that is logged. -#}
{% macro _log_command() %}
    {{ return(execute and flags.WHICH in ['build', 'run', 'test', 'seed', 'snapshot']) }}
{% endmacro %}

{#-
    The gate: logging is on when dbt executes (not only parses), the command is
    one of the five, and the environment is listed. An invalid mode stops dbt
    here, so a typo is never silent.
-#}
{% macro _log_enabled() %}
    {%- if not dbt_plainsight._log_command() -%}
        {{ return(false) }}
    {%- endif -%}
    {%- do dbt_plainsight._log_mode() -%}
    {{ return(dbt_plainsight._environment() in dbt_plainsight._log_environments()) }}
{% endmacro %}
