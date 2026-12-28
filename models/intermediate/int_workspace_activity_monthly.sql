/*
    One row per workspace per 30-day period in which anybody opened the app.

    `is_messaged` is what "active" means everywhere: somebody sent a message, so
    the team got the value the product exists for. Opening the app to read an old
    message leaves a row here, but does not count.
*/

select
    cohorts.workspace_id,
    {{ period_number('cohorts.created_date', 'activity.activity_date') }} as period_number,
    sum(activity.messages_sent) > 0 as is_messaged,
    sum(activity.messages_sent) as messages_sent

from {{ ref('stg_app__workspace_member_activity') }} as activity
inner join {{ ref('int_workspace_cohorts') }} as cohorts
    on activity.workspace_id = cohorts.workspace_id
where activity.activity_date >= cohorts.created_date
group by 1, 2
