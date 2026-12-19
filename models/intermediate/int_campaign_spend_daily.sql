{{ config(tags=['intermediate']) }}

/*
    Daily advertising spend and delivery, with the campaign's attributes as they
    were on that day.

    The attributes come from the snapshot's validity window rather than from the
    campaign's current state: reporting a day's spend against a campaign's
    present-day budget or status would misattribute every historical number
    after a rename or a channel change.
*/

with stats as (

    select * from {{ ref('stg_ads__campaign_daily_stats') }}

),

campaign_history as (

    select
        campaign_id,
        campaign_name,
        channel,
        objective,
        status,
        daily_budget_usd,
        country_code,
        valid_from,
        valid_to
    from {{ ref('ads_campaigns_snapshot') }}

)

select
    stats.campaign_id,
    stats.stat_date,
    coalesce(campaign_history.campaign_name, 'unknown') as campaign_name,
    coalesce(campaign_history.channel, 'unknown') as channel,
    coalesce(campaign_history.objective, 'unknown') as objective,
    campaign_history.status as status_on_day,
    campaign_history.daily_budget_usd as daily_budget_usd_on_day,
    campaign_history.country_code,
    stats.impressions,
    stats.clicks,
    stats.spend_usd,
    stats.conversions,
    stats.revision

from stats
left join campaign_history
    on stats.campaign_id = campaign_history.campaign_id
    -- Point-in-time join: the version that was in force on the stat date.
        and cast(stats.stat_date as timestamp_ntz) >= {{ utc_timestamp('campaign_history.valid_from') }}
        and cast(stats.stat_date as timestamp_ntz) < coalesce(
            {{ utc_timestamp('campaign_history.valid_to') }},
            cast('9999-12-31 23:59:59' as timestamp_ntz)
        )
