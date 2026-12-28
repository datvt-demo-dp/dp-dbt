{#-
    The magic moment and its outcome, one value per workspace. Aggregates over
    `int_workspace_activity_monthly`, for a query grouped by workspace.

    Days 0-29 and days 90-119 are kept apart on purpose: with a lifetime message
    count, teams that stayed longer would pass the threshold because they stayed.
-#}
{% macro messages_first_30_days(activity) -%}
    coalesce(max(case
        when {{ activity }}.period_number = 0 then {{ activity }}.messages_sent
    end), 0)
{%- endmacro %}


{#- 1 if somebody sent a message in the workspace's month 3, otherwise 0. -#}
{% macro active_in_month_3(activity) -%}
    coalesce(max(case
        when {{ activity }}.period_number = 3 and {{ activity }}.is_messaged then 1
    end), 0)
{%- endmacro %}
