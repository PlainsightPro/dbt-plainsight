{#-
    Adapter support.

    The package targets four adapters: fabric, sqlserver, duckdb and databricks.
    Every macro whose SQL differs between them goes through adapter.dispatch and
    has one variant per adapter. fabric and sqlserver share one T-SQL
    implementation (tsql__<macro>); both variants are written out because
    dbt-sqlserver stopped inheriting from dbt-fabric in 1.9.1, so a fabric__
    macro alone is not found on SQL Server.

    A project can override any variant through dbt's dispatch configuration:

        dispatch:
          - macro_namespace: dbt_plainsight
            search_order: ['my_project', 'dbt_plainsight']
-#}

{#- Raised by the default__ variant of every dispatched macro. -#}
{% macro unsupported_adapter(macro_name) %}
    {{ exceptions.raise_compiler_error(
        "dbt_plainsight." ~ macro_name ~ " supports the adapters fabric, sqlserver, duckdb and databricks; '"
        ~ adapter.type() ~ "' is not one of them."
    ) }}
{% endmacro %}
