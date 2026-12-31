{#-
    The run column: which dbt run wrote this row.

    batch_id() is the expression alone, audit_column() adds the column name
    dbt_batch_id. The value is dbt's invocation_id, the same value that
    identifies the run in the log table dim_dbt_batch, so any row can be traced
    to its run.

    Usage (as the last item of a select list):
        select
            ...,
            {{ dbt_plainsight.audit_column() }}
        from source_data
-#}
{% macro batch_id() %}
    {{ return(dbt_plainsight.cast_as("'" ~ invocation_id ~ "'", 'text(36)')) }}
{% endmacro %}

{% macro audit_column() %}
    {{ return(dbt_plainsight.batch_id() ~ ' as dbt_batch_id') }}
{% endmacro %}
