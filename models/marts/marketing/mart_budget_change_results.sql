{{
    config(
        materialized='table',
        tags=['marts', 'marketing']
    )
}}

/*
    What happened after budgets moved between campaigns.

    Each campaign has a row for the months before the review and one for the
    months after, zeros included: a stopped campaign spending nothing is part of
    the result.

    Only whole months whose signups have all had 30 days to pay are compared.
    Without that, the newest months always look worse than they are.

    This is a before and after, not an experiment. `action = 'unchanged'` is the
    closest thing here to a control group: what moved there moved without us.
*/

{% set review_date = "cast('" ~ var('budget_review_date') ~ "' as date)" %}

with daily as (

    select
        *,
        case when stat_date < {{ review_date }} then 'before' else 'after' end as period,
        dateadd('day', 30, last_day(stat_date, 'month')) <= {{ utc_today() }} as is_comparable
    from {{ ref('fct_campaign_performance_daily') }}

),

budgets as (

    -- The budget in force on either side of the review, from campaign history.
    select
        campaign_id,
        max_by(
            case when period = 'before' then daily_budget_usd_on_day end,
            case when period = 'before' then stat_date end
        ) as budget_before_usd,
        min_by(
            case when period = 'after' then daily_budget_usd_on_day end,
            case when period = 'after' then stat_date end
        ) as budget_after_usd
    from daily
    group by campaign_id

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
        sum(customers_won_in_30_days) as customers_won_in_30_days,
        sum(mrr_won_in_30_days_usd) as mrr_won_in_30_days_usd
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

    case
        when budgets.budget_before_usd is null then 'new'
        when budgets.budget_after_usd is null then 'stopped'
        when budgets.budget_after_usd > budgets.budget_before_usd then 'raised'
        when budgets.budget_after_usd < budgets.budget_before_usd then 'cut'
        else 'unchanged'
    end as action,
    coalesce(budgets.budget_before_usd, 0) as budget_before_usd,
    coalesce(budgets.budget_after_usd, 0) as budget_after_usd,

    coalesce(totals.spend_usd, 0) as spend_usd,
    coalesce(totals.platform_conversions, 0) as platform_conversions,
    coalesce(totals.signups, 0) as signups,
    coalesce(totals.customers_won_in_30_days, 0) as customers_won_in_30_days,
    coalesce(totals.mrr_won_in_30_days_usd, 0) as mrr_won_in_30_days_usd

from budgets
cross join periods
inner join {{ ref('dim_campaigns') }} as campaigns
    on budgets.campaign_id = campaigns.campaign_id
left join totals
    on budgets.campaign_id = totals.campaign_id
        and periods.period = totals.period
