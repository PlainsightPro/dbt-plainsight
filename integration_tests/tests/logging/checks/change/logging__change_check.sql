{#- The tag of the node changed between two runs: one row, updated, not duplicated. -#}
{%- set n = logging__t('dim_dbt_node') -%}
{%- set b = logging__t('dim_dbt_batch') -%}
{{ logging__check([
    ['node rows', 'null', 'from (select count(*) as c from ' ~ n ~ ') x where x.c <> 1'],
    ['tag not updated', 'x.tags', 'from ' ~ n ~ " x where " ~ logging__differs('x.tags', dbt_plainsight._lit_text('tag_two', 'text(100)'))],
    ['updated_at did not move', 'null', 'from ' ~ n ~ ' x where x.updated_at <= x.first_seen_at'],
    ['batch rows', 'null', 'from (select count(*) as c from ' ~ b ~ ') x where x.c <> 2']
]) }}
