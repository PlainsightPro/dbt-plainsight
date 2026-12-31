{#- Fails at run time on every adapter: the text is not a number. -#}
select cast('not a number' as {{ dbt_plainsight.type_sql('int') }}) as broken_value
