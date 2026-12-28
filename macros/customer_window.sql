{#-
    A customer is "won" if their workspace pays within 60 days of the signup:
    they create the workspace first, try it, and then pay. Counting later
    payments too would flatter old signups, which have had longer to pay.

    True once everybody who signed up in that month has had their 60 days.
-#}
{% macro month_has_had_60_days(date_column) -%}
    dateadd('day', 60, last_day({{ date_column }}, 'month')) <= {{ utc_today() }}
{%- endmacro %}
