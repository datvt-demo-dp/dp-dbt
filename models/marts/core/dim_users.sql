{{
    config(
        materialized='table',
        tags=['marts', 'core'],
        cluster_by=['signup_date']
    )
}}

/*
    One row per user as they are now, with their acquisition attributes as they
    were at signup.

    Deleted users are excluded: this is the dimension for reporting on users who
    exist. The history of the ones who no longer do is in
    `hist_app__users`, where `is_deleted` marks them -- a deletion is a fact
    about a user, not a reason to lose them.

    No name and no raw email address: the reporting role reads this schema.
*/

with current_users as (

    select
        user_id,
        email,
        country_code,
        signup_channel,
        acquisition_campaign_id,
        plan,
        status,
        created_at,
        valid_from as current_version_from,
        version_number as total_versions
    from {{ ref('hist_app__users') }}
    where is_current
        and not is_deleted

),

cohorts as (

    select
        user_id,
        signup_date,
        cohort_week,
        cohort_month,
        is_attributed
    from {{ ref('int_user_cohorts') }}

),

engagement as (

    select
        user_id,
        min(activity_date) as first_active_date,
        max(activity_date) as last_active_date,
        count(distinct activity_date) as active_days,
        sum(sessions_count) as total_sessions
    from {{ ref('int_user_activity_daily') }}
    group by user_id

)

select
    current_users.user_id,
    -- Enough to count people or match an ad platform's audience list, without
    -- letting a report reader see who they are. Pseudonymous, not anonymous:
    -- anyone who already has an address can hash it and look for it.
    sha2(current_users.email, 256) as email_hash,
    current_users.country_code,
    current_users.signup_channel,
    current_users.acquisition_campaign_id,
    current_users.plan,
    current_users.status,
    current_users.created_at,
    cohorts.signup_date,
    cohorts.cohort_week,
    cohorts.cohort_month,
    cohorts.is_attributed,

    current_users.plan <> 'free' as is_paid,
    current_users.status = 'active' as is_active,
    current_users.total_versions as version_count,
    current_users.current_version_from as current_since,

    engagement.first_active_date,
    engagement.last_active_date,
    coalesce(engagement.active_days, 0) as active_days,
    coalesce(engagement.total_sessions, 0) as total_sessions,
    datediff('day', cohorts.signup_date, {{ utc_today() }}) as days_since_signup

from current_users
inner join cohorts
    on current_users.user_id = cohorts.user_id
left join engagement
    on current_users.user_id = engagement.user_id
