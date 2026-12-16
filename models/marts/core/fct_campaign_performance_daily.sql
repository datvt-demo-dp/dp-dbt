{{
    config(
        materialized='table',
        tags=['marts', 'core'],
        cluster_by=['stat_date']
    )
}}

/*
    One row per campaign per day: what it cost and what it produced.

    Spend comes from the advertising API, signups from the application database.
    A day's spend is final once the restatement window has passed, which
    `is_final` flags -- a dashboard that compares yesterday with last week is
    otherwise comparing a provisional number with a settled one.
*/

with spend as (

    select * from {{ ref('int_campaign_spend_daily') }}

),

signups as (

    select
        campaign_id,
        signup_date,
        signups,
        converted_signups,
        still_paying,
        current_mrr_usd
    from {{ ref('int_signup_attribution') }}

)

select
    spend.campaign_id,
    spend.stat_date,
    spend.campaign_name,
    spend.channel,
    spend.objective,
    spend.status_on_day,
    spend.country_code,

    spend.impressions,
    spend.clicks,
    spend.spend_usd,
    spend.conversions as platform_conversions,
    spend.revision as stats_revision,

    coalesce(signups.signups, 0) as signups,
    coalesce(signups.converted_signups, 0) as converted_signups,
    coalesce(signups.still_paying, 0) as still_paying,
    coalesce(signups.current_mrr_usd, 0) as current_mrr_usd,

    {{ dbt_utils.safe_divide('spend.clicks', 'spend.impressions') }} as click_through_rate,
    {{ dbt_utils.safe_divide('spend.spend_usd', 'spend.clicks') }} as cost_per_click,
    {{ dbt_utils.safe_divide('spend.spend_usd * 1000', 'spend.impressions') }} as cost_per_mille,
    {{ dbt_utils.safe_divide('spend.spend_usd', 'signups.signups') }} as cost_per_signup,

    spend.stat_date < dateadd(
        'day', -{{ var('ads_restatement_window_days') }}, current_date()
    ) as is_final

from spend
left join signups
    on spend.campaign_id = signups.campaign_id
        and spend.stat_date = signups.signup_date
