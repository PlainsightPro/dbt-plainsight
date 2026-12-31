{#- Cases 6 and 9: the default and the explicit durable key name; the column order. -#}
{{ it__cases([
    ['default_durable_key_name', it__text("'" ~ history__column_names(ref('history__dimension')) ~ "'"),
     "'member_key,member_durable_key,label,city,grade,phone,valid_from,valid_to,is_current,dbt_batch_id'"],
    ['explicit_durable_key_name', it__text("'" ~ history__column_names(ref('history__dimension_explicit')) ~ "'"),
     "'member_sk,member_ref,label,city,grade,phone,valid_from,valid_to,is_current,dbt_batch_id'"]
]) }}
