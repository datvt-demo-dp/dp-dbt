{{
    config(
        materialized='table',
        tags=['marts', 'retention']
    )
}}

/*
    The retention triangle: for each signup week, how many of that cohort were
    still active N weeks later.

    Every (cohort, week) cell is present even when nobody came back, because a
    missing row and a zero mean different things and a chart cannot tell them
    apart. The cells that have not happened yet are marked `is_complete = false`
    rather than reported as a collapse in retention.
*/

{% set max_weeks = 12 %}

with cohort_sizes as (

    select
        cohort_week,
        count(distinct user_id) as cohort_users
    from {{ ref('int_user_cohorts') }}
    group by cohort_week

),

week_offsets as (

    {{ integer_series(max_weeks, 'weeks_since_signup') }}

),

activity as (

    select
        cohort_week,
        weeks_since_signup,
        count(distinct user_id) as active_users
    from {{ ref('int_user_activity_daily') }}
    where weeks_since_signup between 0 and {{ max_weeks }}
    group by cohort_week, weeks_since_signup

),

spine as (

    select
        cohort_sizes.cohort_week,
        cohort_sizes.cohort_users,
        week_offsets.weeks_since_signup
    from cohort_sizes
    cross join week_offsets

)

select
    spine.cohort_week,
    spine.weeks_since_signup,
    spine.cohort_users,
    coalesce(activity.active_users, 0) as active_users,

    {{ dbt_utils.safe_divide('coalesce(activity.active_users, 0)', 'spine.cohort_users') }}
        as retention_rate,

    -- A cohort only has a week N once week N has finished for it. Without this
    -- the newest cohorts look like a cliff in every chart.
    dateadd('week', spine.weeks_since_signup + 1, spine.cohort_week) <= {{ utc_today() }}
        as is_complete

from spine
left join activity
    on spine.cohort_week = activity.cohort_week
        and spine.weeks_since_signup = activity.weeks_since_signup
