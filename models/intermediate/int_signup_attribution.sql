{{ config(tags=['intermediate']) }}

/*
    Signups and their eventual value, per campaign per signup day.

    This is the join between the two source systems: the application database
    knows who signed up and what they became worth, the advertising API knows
    what it cost to reach them, and `acquisition_campaign_id` is the only thing
    connecting the two.
*/

{% set won_in_30_days -%}
    subscription_value.first_subscribed_at < dateadd('day', 30, cohorts.signed_up_at)
{%- endset %}

with cohorts as (

    select * from {{ ref('int_user_cohorts') }}

),

subscription_value as (

    -- Current MRR per user. A cancelled subscription contributes nothing now,
    -- but the user still counts as an acquisition that once converted.
    select
        user_id,
        sum(case when status = 'active' then mrr_usd else 0 end) as current_mrr_usd,
        max(case when status = 'active' then 1 else 0 end) = 1 as has_active_subscription,
        min(started_at) as first_subscribed_at,
        min_by(mrr_usd, started_at) as first_mrr_usd
    from {{ ref('hist_app__subscriptions') }}
    where is_current
        and not is_deleted
    group by user_id

)

select
    cohorts.acquisition_campaign_id as campaign_id,
    cohorts.signup_date,
    cohorts.signup_channel,
    cohorts.country_code,
    count(*) as signups,
    count_if(subscription_value.first_subscribed_at is not null) as converted_signups,
    count_if(subscription_value.has_active_subscription) as still_paying,
    coalesce(sum(subscription_value.current_mrr_usd), 0) as current_mrr_usd,

    -- Old signups have had longer to pay and longer to cancel than new ones.
    -- Counting only the first 30 days gives every signup the same chance.
    count_if({{ won_in_30_days }}) as customers_won_in_30_days,
    coalesce(sum(case when {{ won_in_30_days }} then subscription_value.first_mrr_usd end), 0)
        as mrr_won_in_30_days_usd

from cohorts
left join subscription_value
    on cohorts.user_id = subscription_value.user_id
where cohorts.acquisition_campaign_id is not null
group by all
