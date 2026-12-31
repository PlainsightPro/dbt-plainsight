{{ config(severity='warn') }}
select id from {{ ref('logging__fx_table') }}
