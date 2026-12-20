{{
    config(
        materialized='table',
        tags=['marts', 'retention']
    )
}}

/*
    Revenue retention by first-paid month, pricing model and billing period.

    Amounts are kept beside the ratios so that cohorts can be pooled correctly:
    sum the dollars and divide, never average the percentages.

    Four readings of the same customers:
      - `net_revenue_retention` can pass 100%, because survivors add seats;
      - `gross_revenue_retention` caps each customer at their starting MRR;
      - `customer_retention` counts customers still paying;
      - `usage_retention` counts customers still sending messages. On annual
        plans it falls months before the revenue does.
*/

with customers as (

    select
        *,
        cast({{ dbt.date_trunc('month', 'first_paid_date') }} as date) as first_paid_month,
        cast({{ dbt.last_day('first_paid_date', 'month') }} as date) as cohort_last_day,
        -- Charged once at the start, so every later period is compared with it.
        sum(one_time_usd) over (partition by workspace_id) as starting_one_time_usd
    from {{ ref('int_workspace_mrr_monthly') }}

),

totals as (

    select
        first_paid_month,
        pricing_model,
        billing_period,
        period_number,
        count(*) as customers,
        sum(case when mrr_usd > 0 then 1 else 0 end) as paying_customers,
        sum(case when is_using then 1 else 0 end) as using_customers,
        sum(starting_mrr_usd) as starting_mrr_usd,
        sum(mrr_usd) as mrr_usd,
        sum(least(mrr_usd, starting_mrr_usd)) as gross_retained_mrr_usd,
        sum(starting_one_time_usd) as starting_one_time_usd,
        sum(one_time_usd) as one_time_usd,
        sum(recurring_invoiced_usd) as recurring_invoiced_usd,
        min(case
            when {{ period_is_complete('cohort_last_day', 'period_number', 'as_of_date') }} then 1
            else 0
        end) = 1 as is_complete
    from customers
    group by 1, 2, 3, 4

)

select
    *,
    {{ dbt_utils.safe_divide('mrr_usd', 'starting_mrr_usd') }} as net_revenue_retention,
    {{ dbt_utils.safe_divide('gross_retained_mrr_usd', 'starting_mrr_usd') }}
        as gross_revenue_retention,
    {{ dbt_utils.safe_divide('paying_customers', 'customers') }} as customer_retention,
    {{ dbt_utils.safe_divide('using_customers', 'customers') }} as usage_retention,
    -- The mistake the article warns about, computed so it can be shown.
    {{ dbt_utils.safe_divide(
        'mrr_usd + one_time_usd', 'starting_mrr_usd + starting_one_time_usd'
    ) }} as revenue_retention_with_one_time_fees

from totals
