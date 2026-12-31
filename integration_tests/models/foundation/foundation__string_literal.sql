{%- set text50 = dbt_plainsight.type_sql('text(50)') -%}
{%- set lit = dbt_plainsight.string_literal -%}
{{ it__cases([
    ['single_quote', 'cast(' ~ lit("it's") ~ ' as ' ~ text50 ~ ')', "cast('it''s' as " ~ text50 ~ ")"],
    ['backslash',    'cast(' ~ lit("a\\b") ~ ' as ' ~ text50 ~ ')', "cast('a\\b' as " ~ text50 ~ ")"],
    ['plain',        'cast(' ~ lit("plain") ~ ' as ' ~ text50 ~ ')', "cast('plain' as " ~ text50 ~ ")"],
    ['empty',        'cast(' ~ lit("") ~ ' as ' ~ text50 ~ ')', "cast('' as " ~ text50 ~ ")"],
    ['missing',      'cast(' ~ lit(none) ~ ' as ' ~ text50 ~ ')', 'cast(null as ' ~ text50 ~ ')']
]) }}
