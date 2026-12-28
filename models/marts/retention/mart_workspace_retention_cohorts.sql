/*
    Do workspaces stay? Monthly cohorts by 30-day period, split by the ad or
    free channel that brought them.

    Every cell is present, zeros included. A cell the whole cohort has not lived
    through yet is `is_complete = false`; leave it out, or the newest cohorts
    look like a collapse.

    The heatmap, the curves and the comparison of cohorts all come from here:
    sum the workspaces over whatever is being compared, then divide. Never
    average `retention_rate`.
*/

{% set source_columns = 'campaign_id, campaign_name, country_code, channel, acquisition_group' %}

with cohorts as (

    select
        cohort_month,
        cohort_last_day,
        as_of_date,
        {{ source_columns }},
        count(*) as workspaces
    from {{ ref('int_workspace_cohorts') }}
    group by all

),

periods as (

    {{ integer_series(23, 'period_number') }}

),

active as (

    select
        cohorts.cohort_month,
        cohorts.campaign_id,
        cohorts.channel,
        activity.period_number,
        count(*) as active_workspaces
    from {{ ref('int_workspace_activity_monthly') }} as activity
    inner join {{ ref('int_workspace_cohorts') }} as cohorts
        on activity.workspace_id = cohorts.workspace_id
    where activity.is_messaged
    group by all

)

select
    cohorts.cohort_month,
    {{ review_period('cohorts.cohort_month') }} as review_period,
    cohorts.campaign_id,
    cohorts.campaign_name,
    cohorts.country_code,
    cohorts.channel,
    cohorts.acquisition_group,
    periods.period_number,
    cohorts.workspaces,
    coalesce(active.active_workspaces, 0) as active_workspaces,
    {{ dbt_utils.safe_divide('coalesce(active.active_workspaces, 0)', 'cohorts.workspaces') }}
        as retention_rate,
    {{ period_is_complete('cohorts.cohort_last_day', 'periods.period_number', 'cohorts.as_of_date') }}
        as is_complete

from cohorts
cross join periods
left join active
    on cohorts.cohort_month = active.cohort_month
        and cohorts.campaign_id is not distinct from active.campaign_id
        and cohorts.channel = active.channel
        and periods.period_number = active.period_number
