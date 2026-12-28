/*
    Do customers who stay pay more? By first-paid month and 30-day period, split
    by the ad or free channel that brought them.

    Amounts are kept beside the ratios so that cohorts can be pooled correctly:
    sum the dollars and divide, never average the percentages.

    Three readings of the same customers:
      - `customer_retention` counts customers still paying, so it cannot pass 100%;
      - `net_revenue_retention` can, because the ones who stay add seats;
      - `gross_revenue_retention` caps each customer at their starting MRR, which
        shows the loss that growth hides.
*/

with customers as (

    select
        *,
        cast({{ dbt.date_trunc('month', 'first_paid_date') }} as date) as first_paid_month,
        cast({{ dbt.last_day('first_paid_date', 'month') }} as date) as cohort_last_day
    from {{ ref('int_workspace_mrr_monthly') }}

),

totals as (

    select
        first_paid_month,
        campaign_id,
        campaign_name,
        country_code,
        channel,
        acquisition_group,
        period_number,
        count(*) as customers,
        sum(case when mrr_usd > 0 then 1 else 0 end) as paying_customers,
        sum(starting_mrr_usd) as starting_mrr_usd,
        sum(mrr_usd) as mrr_usd,
        sum(least(mrr_usd, starting_mrr_usd)) as gross_retained_mrr_usd,
        min(case
            when {{ period_is_complete('cohort_last_day', 'period_number', 'as_of_date') }} then 1
            else 0
        end) = 1 as is_complete
    from customers
    group by 1, 2, 3, 4, 5, 6, 7

)

select
    *,
    {{ dbt_utils.safe_divide('paying_customers', 'customers') }} as customer_retention,
    {{ dbt_utils.safe_divide('mrr_usd', 'starting_mrr_usd') }} as net_revenue_retention,
    {{ dbt_utils.safe_divide('gross_retained_mrr_usd', 'starting_mrr_usd') }}
        as gross_revenue_retention

from totals
