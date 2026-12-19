{{
    config(
        materialized='table',
        tags=['marts', 'marketing']
    )
}}

/*
    Retention by what acquired the user: the question neither source system can
    answer alone.

    A campaign with the lowest cost per signup is not the best campaign if the
    users it buys never come back. This joins week-4 and week-8 retention onto
    acquisition cost, so the two are read together.
*/

{% set retention_milestones = [1, 4, 8, 12] %}

with cohorts as (

    select * from {{ ref('int_user_cohorts') }}

),

activity as (

    select
        user_id,
        weeks_since_signup
    from {{ ref('int_user_activity_daily') }}

),

user_retention as (

    select
        cohorts.user_id,
        cohorts.acquisition_campaign_id,
        cohorts.signup_channel,
        cohorts.country_code,
        cohorts.cohort_week,
        cohorts.is_paid_now,
        {%- for week in retention_milestones %}
            max(case when activity.weeks_since_signup >= {{ week }} then 1 else 0 end) = 1
                as retained_week_{{ week }}{% if not loop.last %},{% endif %}
        {%- endfor %}
    from cohorts
    left join activity
        on cohorts.user_id = activity.user_id
    group by all

),

by_campaign as (

    select
        acquisition_campaign_id as campaign_id,
        count(*) as users,
        count_if(is_paid_now) as paying_users,
        {%- for week in retention_milestones %}
            count_if(retained_week_{{ week }}) as retained_week_{{ week }}_users,
        {%- endfor %}
        -- A cohort cannot be judged on week 12 before week 12 has happened.
        count_if(
            dateadd('week', {{ retention_milestones | max }} + 1, cohort_week) <= {{ utc_today() }}
        ) as users_old_enough_to_judge
    from user_retention
    where acquisition_campaign_id is not null
    -- One row per campaign. This used to group by signup channel as well, which
    -- gave a campaign a row per channel; the spend joined on below is the whole
    -- campaign's, so dividing it by one channel's retained users overstated
    -- cost_per_retained_user_usd, and the `unique` test on campaign_id caught it.
    group by acquisition_campaign_id

)

select
    by_campaign.campaign_id,
    campaigns.campaign_name,
    campaigns.channel,
    campaigns.objective,
    campaigns.country_code,

    by_campaign.users,
    by_campaign.paying_users,
    by_campaign.users_old_enough_to_judge,

    {%- for week in retention_milestones %}
        by_campaign.retained_week_{{ week }}_users,
    {{ dbt_utils.safe_divide(
        'by_campaign.retained_week_' ~ week ~ '_users', 'by_campaign.users'
    ) }} as retention_week_{{ week }},
    {%- endfor %}

    roi.spend_usd,
    roi.cost_per_signup_usd,
    roi.customer_acquisition_cost_usd,
    roi.annual_return_on_ad_spend,

    -- Cost of acquiring a user who was still there four weeks later. Campaigns
    -- that buy cheap users who never return look expensive by this measure,
    -- which is the point of the model.
    {{ dbt_utils.safe_divide('roi.spend_usd', 'by_campaign.retained_week_4_users') }}
        as cost_per_retained_user_usd

from by_campaign
left join {{ ref('dim_campaigns') }} as campaigns
    on by_campaign.campaign_id = campaigns.campaign_id
left join {{ ref('mart_campaign_roi') }} as roi
    on by_campaign.campaign_id = roi.campaign_id
