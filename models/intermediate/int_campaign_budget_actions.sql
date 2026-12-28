/*
    One row per campaign: what the budget review did to it.

    Compares the budget in force on either side of `var('budget_review_date')`,
    from campaign history. Campaigns without spend on one side were stopped, or
    are new.
*/

{% set review_date = budget_review_date() %}

with budgets as (

    select
        campaign_id,
        max_by(campaign_name, stat_date) as campaign_name,
        max_by(channel, stat_date) as channel,
        max_by(country_code, stat_date) as country_code,
        max_by(
            case when stat_date < {{ review_date }} then daily_budget_usd_on_day end,
            case when stat_date < {{ review_date }} then stat_date end
        ) as budget_before_usd,
        min_by(
            case when stat_date >= {{ review_date }} then daily_budget_usd_on_day end,
            case when stat_date >= {{ review_date }} then stat_date end
        ) as budget_after_usd
    from {{ ref('int_campaign_spend_daily') }}
    group by campaign_id

)

select
    campaign_id,
    campaign_name,
    channel,
    country_code,
    coalesce(budget_before_usd, 0) as budget_before_usd,
    coalesce(budget_after_usd, 0) as budget_after_usd,
    case
        when budget_before_usd is null then 'new'
        when budget_after_usd is null then 'stopped'
        when budget_after_usd > budget_before_usd then 'raised'
        when budget_after_usd < budget_before_usd then 'cut'
        else 'unchanged'
    end as action
from budgets
