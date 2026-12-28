{#- The day budgets last moved between campaigns, as a date. -#}
{% macro budget_review_date() -%}
    cast('{{ var("budget_review_date") }}' as date)
{%- endmacro %}


{#- Which side of the budget review a date falls on. -#}
{% macro review_period(date_column) -%}
    case when {{ date_column }} < {{ budget_review_date() }} then 'before' else 'after' end
{%- endmacro %}
