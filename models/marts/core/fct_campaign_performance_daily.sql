{{
    config(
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

    -- Attribution is held per campaign, day, channel *and country*; this table
    -- is per campaign per day. Joining it unrolled repeated each day's spend
    -- once for every country that signed up, double-counting it.
    select
        campaign_id,
        signup_date,
        sum(signups) as signups,
        sum(converted_signups) as converted_signups,
        sum(still_paying) as still_paying,
        sum(current_mrr_usd) as current_mrr_usd,
        sum(customers_won_in_60_days) as customers_won_in_60_days,
        sum(mrr_won_in_60_days_usd) as mrr_won_in_60_days_usd
    from {{ ref('int_signup_attribution') }}
    group by campaign_id, signup_date

)

select
    spend.campaign_id,
    spend.stat_date,
    spend.campaign_name,
    spend.channel,
    spend.objective,
    spend.status_on_day,
    spend.daily_budget_usd_on_day,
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
    coalesce(signups.customers_won_in_60_days, 0) as customers_won_in_60_days,
    coalesce(signups.mrr_won_in_60_days_usd, 0) as mrr_won_in_60_days_usd,

    {{ dbt_utils.safe_divide('spend.clicks', 'spend.impressions') }} as click_through_rate,
    {{ dbt_utils.safe_divide('spend.spend_usd', 'spend.clicks') }} as cost_per_click,
    {{ dbt_utils.safe_divide('spend.spend_usd * 1000', 'spend.impressions') }} as cost_per_mille,
    {{ dbt_utils.safe_divide('spend.spend_usd', 'signups.signups') }} as cost_per_signup,

    spend.stat_date < dateadd(
        'day', -{{ var('ads_restatement_window_days') }}, {{ utc_today() }}
    ) as is_final,

    -- Everybody who signed up in this month has had 60 days to pay.
    {{ month_has_had_60_days('spend.stat_date') }} as is_comparable

from spend
left join signups
    on spend.campaign_id = signups.campaign_id
        and spend.stat_date = signups.signup_date
