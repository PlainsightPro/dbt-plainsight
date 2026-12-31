{#-
    True when two expressions differ, treating two missing values as equal.

    Written out instead of `is distinct from`, which SQL Server only knows
    from version 2022.
-#}
{% macro is_distinct(left, right) %}
    {{ return(
        '((' ~ left ~ ' <> ' ~ right ~ ')'
        ~ ' or (' ~ left ~ ' is null and ' ~ right ~ ' is not null)'
        ~ ' or (' ~ left ~ ' is not null and ' ~ right ~ ' is null))'
    ) }}
{% endmacro %}
