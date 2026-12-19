{{ config(tags=['intermediate']) }}

/*
    One row per user per day they were active, with how far that day sits from
    their signup. `days_since_signup` and `weeks_since_signup` are what every
    retention question is eventually asked in terms of.
*/

with sessions as (

    select
        user_id,
        {{ utc_date('started_at') }} as activity_date,
        session_id,
        duration_seconds
    from {{ ref('stg_app__sessions') }}

),

cohorts as (

    select
        user_id,
        signup_date,
        cohort_week
    from {{ ref('int_user_cohorts') }}

)

select
    sessions.user_id,
    sessions.activity_date,
    cohorts.signup_date,
    cohorts.cohort_week,
    datediff('day', cohorts.signup_date, sessions.activity_date) as days_since_signup,
    -- Floor division, so day 0-6 is week 0. `datediff('week', ...)` counts
    -- calendar-week boundaries instead, which would put a Sunday signup's
    -- Monday into week 1.
    floor(
        datediff('day', cohorts.signup_date, sessions.activity_date) / 7
    ) as weeks_since_signup,
    count(distinct sessions.session_id) as sessions_count,
    sum(sessions.duration_seconds) as total_duration_seconds

from sessions
inner join cohorts
    on sessions.user_id = cohorts.user_id
-- A session cannot precede the signup it belongs to; if one does, the cause is
-- a data problem and it must not become negative-week retention.
where sessions.activity_date >= cohorts.signup_date
group by all
