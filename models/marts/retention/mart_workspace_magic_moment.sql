{{
    config(
        materialized='table',
        tags=['marts', 'retention']
    )
}}

/*
    Does sending N messages in the first 30 days separate the teams that stay?

    The threshold is measured over days 0-29 and the outcome over days 90-119.
    Keeping them apart matters: with a lifetime message count, teams that stayed
    longer would pass the threshold because they stayed.

    This finds a correlation. Whether pushing a team past the threshold would
    make it stay is a question for an experiment.
*/

with thresholds as (

    {% for threshold in [250, 500, 1000, 1500, 2000, 2500, 3000, 4000, 5000] %}
        select {{ threshold }} as message_threshold
        {% if not loop.last %}union all{% endif %}
    {% endfor %}

),

workspaces as (

    select
        cohorts.workspace_id,
        coalesce(max(case
            when activity.period_number = 0 then activity.messages_sent
        end), 0) as messages_first_30_days,
        coalesce(max(case
            when activity.period_number = 3 and activity.is_messaged then 1
        end), 0) as is_retained
    from {{ ref('int_workspace_cohorts') }} as cohorts
    left join {{ ref('int_workspace_activity_monthly') }} as activity
        on cohorts.workspace_id = activity.workspace_id
    where {{ period_is_complete('cohorts.created_date', '3', 'cohorts.as_of_date') }}
    group by 1

),

totals as (

    select
        thresholds.message_threshold,
        count(*) as workspaces,
        sum(workspaces.is_retained) as retained_workspaces,
        sum(case
            when workspaces.messages_first_30_days >= thresholds.message_threshold then 1
            else 0
        end) as reached_workspaces,
        sum(case
            when workspaces.messages_first_30_days >= thresholds.message_threshold
                then workspaces.is_retained
            else 0
        end) as reached_and_retained
    from thresholds
    cross join workspaces
    group by 1

)

select
    message_threshold,
    workspaces,
    reached_workspaces,
    workspaces - reached_workspaces as missed_workspaces,
    reached_and_retained,
    retained_workspaces - reached_and_retained as missed_and_retained,
    {{ dbt_utils.safe_divide('reached_workspaces', 'workspaces') }} as reached_share,
    {{ dbt_utils.safe_divide('reached_and_retained', 'reached_workspaces') }}
        as retention_if_reached,
    {{ dbt_utils.safe_divide(
        'retained_workspaces - reached_and_retained', 'workspaces - reached_workspaces'
    ) }} as retention_if_missed,
    -- Share of teams the threshold sorts correctly: reached and stayed, or
    -- missed and left.
    {{ dbt_utils.safe_divide(
        'reached_and_retained + workspaces - reached_workspaces'
        ~ ' - retained_workspaces + reached_and_retained',
        'workspaces'
    ) }} as sorted_correctly

from totals
