/*
    One row per workspace: when it started and what it can be sliced by.

    `as_of_date` is the last day with any activity, not the clock. The source is
    a fixed history, and measuring it against today would mark periods complete
    that nobody has data for.
*/

with workspaces as (

    select * from {{ ref('stg_workspace__workspaces') }}

),

activity as (

    select * from {{ ref('stg_workspace__member_activity') }}

),

as_of as (

    select max(activity_date) as as_of_date from activity

),

early_integrations as (

    select distinct workspaces.workspace_id
    from workspaces
    inner join activity
        on workspaces.workspace_id = activity.workspace_id
    where activity.integrations_connected > 0
        and {{ dbt.datediff('workspaces.created_on', 'activity.activity_date', 'day') }} < 14

)

select
    workspaces.workspace_id,
    workspaces.segment,
    workspaces.country_code,
    workspaces.signup_channel,
    workspaces.created_by_user_id,
    workspaces.created_on,
    cast({{ dbt.date_trunc('month', 'workspaces.created_on') }} as date) as cohort_month,
    cast({{ dbt.last_day('workspaces.created_on', 'month') }} as date) as cohort_last_day,
    early_integrations.workspace_id is not null as connected_integration_early,
    as_of.as_of_date

from workspaces
cross join as_of
left join early_integrations
    on workspaces.workspace_id = early_integrations.workspace_id
