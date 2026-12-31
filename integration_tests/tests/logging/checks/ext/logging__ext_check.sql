{#- The external run id given as a var is stored. -#}
{%- set b = logging__t('dim_dbt_batch') -%}
{{ logging__check([
    ['external run id', 'x.external_run_id', 'from ' ~ b ~ ' x where ' ~ logging__differs('x.external_run_id', dbt_plainsight._lit_text('ext-run-42', 'text(200)'))],
    ['batch rows', 'null', 'from (select count(*) as c from ' ~ b ~ ') x where x.c <> 1']
]) }}
