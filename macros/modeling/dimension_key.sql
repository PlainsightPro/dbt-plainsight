{#-
    The key a fact row holds for one dimension, for hand-written facts.
    fact() writes this itself.

    A dimension key in a fact is never missing:
        the row has no member (not applicable)   -1
        the value must be treated as unknown     -2
        a member is found                        its key
        anything else                            -2

    Arguments
        member_key           the key column of the joined dimension, for example
                             customer_members.customer_key (from a left join)
        not_applicable_when  condition that gives -1, optional
        unknown_when         condition that gives -2 before a member is looked for, optional

    Usage:
        select
            {{ dbt_plainsight.dimension_key(
                'customer_members.customer_key',
                not_applicable_when='sales.customer_id is null'
            ) }} as customer_key
        from sales
        left join customer_members
            on customer_members.customer_id = sales.customer_id
-#}
{% macro dimension_key(member_key, not_applicable_when=none, unknown_when=none) %}
    {%- set not_applicable = dbt_plainsight.cast_as('-1', 'bigint') -%}
    {%- set unknown = dbt_plainsight.cast_as('-2', 'bigint') -%}
    {%- set found = 'coalesce(' ~ member_key ~ ', ' ~ unknown ~ ')' -%}

    {%- if not_applicable_when is none and unknown_when is none -%}
        {{ return(found) }}
    {%- endif -%}

    {%- set branches = [] -%}
    {%- if not_applicable_when is not none -%}
        {%- do branches.append('when ' ~ not_applicable_when ~ ' then ' ~ not_applicable) -%}
    {%- endif -%}
    {%- if unknown_when is not none -%}
        {%- do branches.append('when ' ~ unknown_when ~ ' then ' ~ unknown) -%}
    {%- endif -%}
    {{ return('case ' ~ branches | join(' ') ~ ' else ' ~ found ~ ' end') }}
{% endmacro %}
