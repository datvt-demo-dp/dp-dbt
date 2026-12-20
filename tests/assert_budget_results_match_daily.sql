/*
    The before and after add up to the daily table over the same months. A
    campaign lost in a join would otherwise change the verdict on a budget
    decision, with nothing to show for it.
*/

with results as (

    select
        sum(spend_usd) as spend_usd,
        sum(signups) as signups,
        sum(customers_won_in_30_days) as customers
    from {{ ref('mart_budget_change_results') }}

),

daily as (

    select
        sum(spend_usd) as spend_usd,
        sum(signups) as signups,
        sum(customers_won_in_30_days) as customers
    from {{ ref('fct_campaign_performance_daily') }}
    where dateadd('day', 30, last_day(stat_date, 'month')) <= {{ utc_today() }}

)

select
    results.spend_usd as spend_in_results,
    daily.spend_usd as spend_in_daily,
    results.signups as signups_in_results,
    daily.signups as signups_in_daily,
    results.customers as customers_in_results,
    daily.customers as customers_in_daily
from results
cross join daily
where abs(coalesce(results.spend_usd, 0) - coalesce(daily.spend_usd, 0)) > 0.01
    or coalesce(results.signups, 0) <> coalesce(daily.signups, 0)
    or coalesce(results.customers, 0) <> coalesce(daily.customers, 0)
