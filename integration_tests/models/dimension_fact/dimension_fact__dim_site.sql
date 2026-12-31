{{ dbt_plainsight.dimension(
    source  = ref('dimension_fact__src_site'),
    key     = {'site_key': 'site_pk'},
    columns = {'region': 'text(10)', 'site_code': 'text(10)'}
) }}
