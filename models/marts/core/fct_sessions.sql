{{
    config(
        materialized='table',
        tags=['marts', 'core'],
        cluster_by=['session_date']
    )
}}

/* One row per session, with the user's cohort attached for slicing. */

select
    sessions.session_id,
    sessions.user_id,
    sessions.device,
    sessions.started_at,
    sessions.ended_at,
    {{ utc_date('sessions.started_at') }} as session_date,
    sessions.duration_seconds,

    cohorts.signup_date,
    cohorts.cohort_week,
    cohorts.signup_channel,
    cohorts.acquisition_campaign_id,
    cohorts.country_code,

    datediff('day', cohorts.signup_date, {{ utc_date('sessions.started_at') }})
        as days_since_signup

from {{ ref('stg_app__sessions') }} as sessions
inner join {{ ref('int_user_cohorts') }} as cohorts
    on sessions.user_id = cohorts.user_id
