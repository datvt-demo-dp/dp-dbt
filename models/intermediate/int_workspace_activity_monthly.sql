/*
    One row per workspace per 30-day period in which anybody opened the app.

    Two definitions of "active" side by side. `is_messaged` is the one that
    counts: somebody got the value the product exists for. `is_opened` is what a
    login-based metric would report.
*/

select
    cohorts.workspace_id,
    {{ period_number('cohorts.created_date', 'activity.activity_date') }} as period_number,
    true as is_opened,
    sum(activity.messages_sent) > 0 as is_messaged,
    sum(activity.messages_sent) as messages_sent

from {{ ref('stg_app__workspace_member_activity') }} as activity
inner join {{ ref('int_workspace_cohorts') }} as cohorts
    on activity.workspace_id = cohorts.workspace_id
where activity.activity_date >= cohorts.created_date
group by 1, 2
