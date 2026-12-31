{#- Its tag depends on a var, so a second run can change an attribute of the node. -#}
{{ config(materialized='table', tags=[var('logging_tag', 'tag_one')]) }}
select 1 as id
