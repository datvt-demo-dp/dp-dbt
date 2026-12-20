{{
    config(
        materialized='table',
        tags=['marts', 'retention']
    )
}}

/*
    The retention heatmap: monthly signup cohorts by 30-day period.

    Every cell is present, zeros included. A cell the whole cohort has not lived
    through yet is `is_complete = false`; charts should leave it out rather than
    show it as a collapse.
*/

with cohorts as (

    select
        cohort_month,
        cohort_last_day,
        as_of_date,
        count(*) as workspaces
    from {{ ref('int_workspace_cohorts') }}
    group by 1, 2, 3

),

periods as (

    {{ integer_series(23, 'period_number') }}

),

active as (

    select
        cohorts.cohort_month,
        activity.period_number,
        count(*) as opened_workspaces,
        sum(case when activity.is_messaged then 1 else 0 end) as active_workspaces
    from {{ ref('int_workspace_activity_monthly') }} as activity
    inner join {{ ref('int_workspace_cohorts') }} as cohorts
        on activity.workspace_id = cohorts.workspace_id
    group by 1, 2

)

select
    cohorts.cohort_month,
    periods.period_number,
    cohorts.workspaces,
    coalesce(active.active_workspaces, 0) as active_workspaces,
    coalesce(active.opened_workspaces, 0) as opened_workspaces,
    {{ dbt_utils.safe_divide('coalesce(active.active_workspaces, 0)', 'cohorts.workspaces') }}
        as retention_rate,
    {{ dbt_utils.safe_divide('coalesce(active.opened_workspaces, 0)', 'cohorts.workspaces') }}
        as opened_rate,
    {{ period_is_complete('cohorts.cohort_last_day', 'periods.period_number', 'cohorts.as_of_date') }}
        as is_complete

from cohorts
cross join periods
left join active
    on cohorts.cohort_month = active.cohort_month
        and periods.period_number = active.period_number
