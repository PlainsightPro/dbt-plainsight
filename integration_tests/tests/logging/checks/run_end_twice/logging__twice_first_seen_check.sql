{#- Nothing changed between the two runs: the node rows are not written again. -#}
{%- set n = logging__t('dim_dbt_node') -%}
{%- set b = logging__t('dim_dbt_batch') -%}
{{ logging__check([
    ['node written again', 'x.node_name', 'from ' ~ n ~ ' x where x.first_seen_at <> x.updated_at'],
    ['first seen after the second run started', 'x.node_name',
        'from ' ~ n ~ ' x where x.first_seen_at >= (select max(y.started_at) from ' ~ b ~ ' y)'],
    ['two runs with one id', 'null', 'from (select count(distinct dbt_batch_id) as c from ' ~ b ~ ') x where x.c <> 2']
]) }}
