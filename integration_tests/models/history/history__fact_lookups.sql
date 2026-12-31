{#- Case 10: the version keys found, per fact row, against the expected seed. -#}
select
    concat('row ', cast(f.fact_key as {{ dbt_plainsight.type_sql('text(20)') }}), ' by date') as case_name,
    f.member_key_on_date as actual,
    e.expected_date_key as expected
from {{ ref('history__fact') }} f
inner join {{ ref('history__expected_lookups') }} e on e.fact_id = f.fact_key

union all

select
    concat('row ', cast(f.fact_key as {{ dbt_plainsight.type_sql('text(20)') }}), ' by moment') as case_name,
    f.member_key_on_moment as actual,
    e.expected_moment_key as expected
from {{ ref('history__fact') }} f
inner join {{ ref('history__expected_lookups') }} e on e.fact_id = f.fact_key

union all

select
    concat('renamed columns, row ', cast(f.fact_key as {{ dbt_plainsight.type_sql('text(20)') }}), ' by date') as case_name,
    f.member_key_on_date as actual,
    e.expected_date_key as expected
from {{ ref('history__fact_renamed') }} f
inner join {{ ref('history__expected_lookups') }} e on e.fact_id = f.fact_key

union all

select
    concat('renamed columns, row ', cast(f.fact_key as {{ dbt_plainsight.type_sql('text(20)') }}), ' by moment') as case_name,
    f.member_key_on_moment as actual,
    e.expected_moment_key as expected
from {{ ref('history__fact_renamed') }} f
inner join {{ ref('history__expected_lookups') }} e on e.fact_id = f.fact_key

union all

select
    'fact row count' as case_name,
    (select cast(count(*) as {{ dbt_plainsight.type_sql('bigint') }}) from {{ ref('history__fact') }}) as actual,
    (select cast(count(*) as {{ dbt_plainsight.type_sql('bigint') }}) from {{ ref('history__expected_lookups') }}) as expected
