{#-
    Workspace retention counts in 30-day periods from each customer's own start,
    so period 0 is days 0-29 for everybody. Calendar months would give a team
    that signed up on the 31st a first "month" one day long.
-#}
{% macro period_number(start_date, event_date) -%}
    cast(floor({{ dbt.datediff(start_date, event_date, 'day') }} / 30) as integer)
{%- endmacro %}


{#- The first day of period `period`, for something that started on `start_date`. -#}
{% macro period_start(start_date, period) -%}
    cast({{ dbt.dateadd('day', '30 * ' ~ period, start_date) }} as date)
{%- endmacro %}


{#-
    True once period `period` has finished for everything that started on or
    before `last_start_date`. Pass a cohort's last possible start date, and a
    cohort is only judged when all of its members can be.
-#}
{% macro period_is_complete(last_start_date, period, as_of_date) -%}
    cast({{ dbt.dateadd('day', '30 * ' ~ period ~ ' + 29', last_start_date) }} as date)
        <= {{ as_of_date }}
{%- endmacro %}
