{{
    config(
        materialized='table',
        tags=['marts', 'core']
    )
}}

/*
    One row per advertising campaign as it is now, with its lifetime totals.

    Built from the snapshot's current version rather than from staging, so the
    dimension and the point-in-time history can never disagree about what a
    campaign's current state is.
*/

with current_campaigns as (

    select
        campaign_id,
        campaign_name,
        channel,
        objective,
        status,
        daily_budget_usd,
        country_code,
        started_on,
        created_at,
        valid_from as current_since,
        is_deleted
    from {{ ref('ads_campaigns_snapshot') }}
    where valid_to is null

),

lifetime as (

    select
        campaign_id,
        min(stat_date) as first_stat_date,
        max(stat_date) as last_stat_date,
        count(*) as active_days,
        sum(impressions) as lifetime_impressions,
        sum(clicks) as lifetime_clicks,
        sum(spend_usd) as lifetime_spend_usd,
        sum(conversions) as lifetime_conversions
    from {{ ref('int_campaign_spend_daily') }}
    group by campaign_id

)

select
    current_campaigns.campaign_id,
    current_campaigns.campaign_name,
    current_campaigns.channel,
    current_campaigns.objective,
    current_campaigns.status,
    current_campaigns.daily_budget_usd,
    current_campaigns.country_code,
    current_campaigns.started_on,
    current_campaigns.created_at,
    current_campaigns.current_since,
    coalesce(current_campaigns.is_deleted, false) as is_deleted,

    lifetime.first_stat_date,
    lifetime.last_stat_date,
    coalesce(lifetime.active_days, 0) as reported_days,
    coalesce(lifetime.lifetime_impressions, 0) as lifetime_impressions,
    coalesce(lifetime.lifetime_clicks, 0) as lifetime_clicks,
    coalesce(lifetime.lifetime_spend_usd, 0) as lifetime_spend_usd,
    coalesce(lifetime.lifetime_conversions, 0) as lifetime_conversions,

    {{ dbt_utils.safe_divide('lifetime.lifetime_clicks', 'lifetime.lifetime_impressions') }}
        as lifetime_ctr,
    {{ dbt_utils.safe_divide('lifetime.lifetime_spend_usd', 'lifetime.lifetime_clicks') }}
        as lifetime_cost_per_click

from current_campaigns
left join lifetime
    on current_campaigns.campaign_id = lifetime.campaign_id
