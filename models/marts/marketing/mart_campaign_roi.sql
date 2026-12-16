{{
    config(
        materialized='table',
        tags=['marts', 'marketing']
    )
}}

/*
    What each campaign cost and what it bought: the model both source systems
    exist to make possible.

    `platform_conversions` is what the advertising platform claims; `signups`
    and `converted_signups` are what the application database can actually
    account for. They are reported side by side rather than reconciled, because
    the gap between the two is itself the interesting number -- it is view-
    through attribution, cross-device matching and a platform's own incentives,
    and no model should quietly pick a winner.
*/

with daily as (

    select * from {{ ref('fct_campaign_performance_daily') }}

),

totals as (

    select
        campaign_id,
        min(stat_date) as first_active_date,
        max(stat_date) as last_active_date,
        count(*) as reported_days,
        sum(impressions) as impressions,
        sum(clicks) as clicks,
        sum(spend_usd) as spend_usd,
        sum(platform_conversions) as platform_conversions,
        sum(signups) as signups,
        sum(converted_signups) as converted_signups,
        sum(still_paying) as still_paying,
        sum(current_mrr_usd) as current_mrr_usd,
        sum(case when is_final then spend_usd else 0 end) as final_spend_usd
    from daily
    group by campaign_id

)

select
    campaigns.campaign_id,
    campaigns.campaign_name,
    campaigns.channel,
    campaigns.objective,
    campaigns.status,
    campaigns.country_code,
    campaigns.started_on,

    totals.first_active_date,
    totals.last_active_date,
    totals.reported_days,
    totals.impressions,
    totals.clicks,
    totals.spend_usd,
    totals.final_spend_usd,
    totals.platform_conversions,
    totals.signups,
    totals.converted_signups,
    totals.still_paying,
    totals.current_mrr_usd,

    -- Cost of acquiring one signup, and one paying customer.
    {{ dbt_utils.safe_divide('totals.spend_usd', 'totals.signups') }}
        as cost_per_signup_usd,
    {{ dbt_utils.safe_divide('totals.spend_usd', 'totals.converted_signups') }}
        as customer_acquisition_cost_usd,

    -- Annualised run rate against lifetime spend. A ratio above 1 means the
    -- campaign has paid for itself within a year at the current MRR.
    {{ dbt_utils.safe_divide('totals.current_mrr_usd * 12', 'totals.spend_usd') }}
        as annual_return_on_ad_spend,

    {{ dbt_utils.safe_divide('totals.converted_signups', 'totals.signups') }}
        as signup_to_paid_rate,
    {{ dbt_utils.safe_divide('totals.signups', 'totals.clicks') }}
        as click_to_signup_rate,
    {{ dbt_utils.safe_divide('totals.clicks', 'totals.impressions') }}
        as click_through_rate,

    -- How far the platform's conversion count is from what the product saw.
    totals.platform_conversions - totals.converted_signups
        as attribution_gap

from {{ ref('dim_campaigns') }} as campaigns
inner join totals
    on campaigns.campaign_id = totals.campaign_id
