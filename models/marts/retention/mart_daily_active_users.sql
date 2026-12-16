{{
    config(
        materialized='table',
        tags=['marts', 'retention'],
        cluster_by=['activity_date']
    )
}}

/*
    Daily, weekly and monthly active users, plus the stickiness ratio.

    Built over a date spine rather than over the activity table, so a day with
    no activity at all still appears, and still counts as a zero inside the
    following 7- and 30-day windows.

    The rolling windows are a range join with a conditional `count(distinct)`,
    not a sum of the daily counts: a user active on two days inside a week is
    one weekly active user, so the windows cannot be derived from the dailies.
*/

with activity as (

    select
        activity_date,
        user_id,
        sessions_count
    from {{ ref('int_user_activity_daily') }}

),

bounds as (

    select
        min(activity_date) as first_date,
        max(activity_date) as last_date
    from activity

),

generated_days as (

    {{ date_series(
        start_expression="(select first_date from bounds)",
        end_expression="(select last_date from bounds)",
        max_days=4000
    ) }}

),

date_spine as (

    select date_day as activity_date
    from generated_days
    where date_day <= (select last_date from bounds)

),

windowed as (

    select
        date_spine.activity_date,

        count(distinct case
            when activity.activity_date = date_spine.activity_date
                then activity.user_id
        end) as daily_active_users,

        count(distinct case
            when activity.activity_date
                between dateadd('day', -6, date_spine.activity_date)
                and date_spine.activity_date
                then activity.user_id
        end) as weekly_active_users,

        count(distinct activity.user_id) as monthly_active_users,

        sum(case
            when activity.activity_date = date_spine.activity_date
                then activity.sessions_count
            else 0
        end) as sessions_count

    from date_spine
    left join activity
    -- The widest window drives the join; the narrower ones are counted
        -- from the same rows with a case expression.
        on activity.activity_date
            between dateadd('day', -29, date_spine.activity_date)
            and date_spine.activity_date
    group by date_spine.activity_date

)

select
    activity_date,
    daily_active_users,
    weekly_active_users,
    monthly_active_users,
    coalesce(sessions_count, 0) as sessions_count,
    {{ dbt_utils.safe_divide('sessions_count', 'daily_active_users') }}
        as sessions_per_active_user,
    {{ dbt_utils.safe_divide('daily_active_users', 'monthly_active_users') }}
        as stickiness
from windowed
