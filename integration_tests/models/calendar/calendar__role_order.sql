{#- The generated calendar under a role: date_dimension() on top of calendar(). -#}
{{ dbt_plainsight.date_dimension(role='order', source=ref('calendar__c1_base')) }}
