/*
    What happened after budgets moved between campaigns.

    Each campaign has a row for the months before the review and one for the
    months after, zeros included: a stopped campaign spending nothing is part of
    the result.

    Only whole months whose signups have all had 60 days to pay are compared.
    Without that, the newest months always look worse than they are.

    This is a before and after, not an experiment. `action = 'unchanged'` is the
    closest thing here to a control group: what moved there moved without us.
*/

with daily as (

    select
        *,
        {{ review_period('stat_date') }} as period
    from {{ ref('fct_campaign_performance_daily') }}

),

periods as (

    select
        period,
        count(distinct date_trunc('month', stat_date)) as months_in_period
    from daily
    where is_comparable
    group by period

),

totals as (

    select
        campaign_id,
        period,
        sum(spend_usd) as spend_usd,
        sum(platform_conversions) as platform_conversions,
        sum(signups) as signups,
        sum(customers_won_in_60_days) as customers_won_in_60_days,
        sum(mrr_won_in_60_days_usd) as mrr_won_in_60_days_usd
    from daily
    where is_comparable
    group by campaign_id, period

)

select
    campaigns.campaign_id,
    campaigns.campaign_name,
    campaigns.channel,
    campaigns.country_code,
    periods.period,
    periods.months_in_period,

    campaigns.action,
    campaigns.budget_before_usd,
    campaigns.budget_after_usd,

    coalesce(totals.spend_usd, 0) as spend_usd,
    coalesce(totals.platform_conversions, 0) as platform_conversions,
    coalesce(totals.signups, 0) as signups,
    coalesce(totals.customers_won_in_60_days, 0) as customers_won_in_60_days,
    coalesce(totals.mrr_won_in_60_days_usd, 0) as mrr_won_in_60_days_usd

from {{ ref('int_campaign_budget_actions') }} as campaigns
cross join periods
left join totals
    on campaigns.campaign_id = totals.campaign_id
        and periods.period = totals.period
