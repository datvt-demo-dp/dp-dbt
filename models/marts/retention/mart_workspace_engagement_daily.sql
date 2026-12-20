{{
    config(
        materialized='table',
        tags=['marts', 'retention']
    )
}}

/*
    Members who sent a message: daily, trailing 7 days, trailing 30 days.

    A member active on day D belongs to the trailing N-day window of days D to
    D + N - 1, or until their next active day takes over. Those stretches never
    overlap, so adding one where each starts and subtracting one where it ends
    counts every member once. It gives the same numbers as the range join in
    `mart_daily_active_users`, without pairing two million rows with 30 days.

    The first 29 days have no full window behind them and are flagged.
*/

with activity as (

    select
        member_id,
        activity_date,
        lead(activity_date) over (
            partition by member_id order by activity_date
        ) as next_active_date
    from {{ ref('stg_app__workspace_member_activity') }}
    where messages_sent > 0

),

changes as (

    select
        activity_date as change_date,
        1 as daily_change,
        1 as weekly_change,
        1 as monthly_change
    from activity
    {% for window, days in [('daily', 1), ('weekly', 7), ('monthly', 30)] %}
        union all
        select
            cast(least(
                {{ dbt.dateadd('day', days, 'activity_date') }},
                coalesce(next_active_date, {{ dbt.dateadd('day', days, 'activity_date') }})
            ) as date) as change_date,
            {{ -1 if window == 'daily' else 0 }} as daily_change,
            {{ -1 if window == 'weekly' else 0 }} as weekly_change,
            {{ -1 if window == 'monthly' else 0 }} as monthly_change
        from activity
    {% endfor %}

),

net_changes as (

    select
        change_date,
        sum(daily_change) as daily_change,
        sum(weekly_change) as weekly_change,
        sum(monthly_change) as monthly_change
    from changes
    group by 1

),

running as (

    select
        change_date as activity_date,
        sum(daily_change) over (
            order by change_date rows between unbounded preceding and current row
        ) as daily_active_members,
        sum(weekly_change) over (
            order by change_date rows between unbounded preceding and current row
        ) as weekly_active_members,
        sum(monthly_change) over (
            order by change_date rows between unbounded preceding and current row
        ) as monthly_active_members,
        min(change_date) over () as first_date
    from net_changes

)

select
    activity_date,
    daily_active_members,
    weekly_active_members,
    monthly_active_members,
    {{ dbt_utils.safe_divide('daily_active_members', 'monthly_active_members') }} as stickiness,
    {{ dbt.datediff('first_date', 'activity_date', 'day') }} >= 29 as has_full_window

from running
-- Windows run on past the end of the data; those days have no activity.
where activity_date <= (select max(activity_date) from activity)
