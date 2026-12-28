/*
    One row per user: when they signed up and what acquired them.

    The acquisition attributes are taken from the user's **first** version, not
    the current one. A later change to `acquisition_campaign_id` must not move
    somebody between cohorts retrospectively -- that is exactly the kind of
    quiet rewriting of history that a Type 2 table exists to prevent.
*/

with first_version as (

    select
        user_id,
        signup_channel,
        acquisition_campaign_id,
        country_code,
        created_at
    from {{ ref('hist_app__users') }}
    where version_number = 1

),

current_version as (

    select
        user_id,
        is_deleted
    from {{ ref('hist_app__users') }}
    where is_current

)

select
    first_version.user_id,
    first_version.signup_channel,
    first_version.acquisition_campaign_id,
    -- Where they came from when no campaign can be named: a free channel, or an
    -- ad whose campaign was never recorded.
    case
        when first_version.acquisition_campaign_id is not null then 'campaign'
        when first_version.signup_channel in ('organic', 'direct', 'referral')
            then first_version.signup_channel
        else 'lost campaign'
    end as acquisition_source,
    first_version.country_code,
    first_version.created_at as signed_up_at,
    {{ utc_date('first_version.created_at') }} as signup_date,
    date_trunc('week', {{ utc_date('first_version.created_at') }}) as cohort_week,
    date_trunc('month', {{ utc_date('first_version.created_at') }}) as cohort_month,
    current_version.is_deleted,
    first_version.acquisition_campaign_id is not null as is_attributed

from first_version
inner join current_version
    on first_version.user_id = current_version.user_id
